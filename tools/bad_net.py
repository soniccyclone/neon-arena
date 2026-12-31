#!/usr/bin/env python3
"""A bad internet connection on this computer: a UDP proxy between a host and those who join it, which adds delay, jitter, loss, doubled and
overtaken packets. It talks to nobody but the host it is told, by default on 127.0.0.1, and changes nothing about the computer's network.

    python3 tools/bad_net.py --ping 100 --loss 2          then join 127.0.0.1:24690 instead of 127.0.0.1

    --ping MS       added round trip, half of it each way (default 100)
    --jitter MS     each packet takes up to so much longer; without --swap they still arrive in order (default 10)
    --spike MS      now and then, on average once a second, nothing gets through for up to so long, and then all of it at once, as on a busy Wi-Fi
    --loss PCT      packets that never arrive, each way on its own (default 0)
    --double PCT    packets that arrive twice
    --swap PCT      packets that are held back for 30 ms, so that later ones overtake them
    --cut SEC       the line goes dead so many seconds after the first packet
    --listen PORT   where to join (default 24690)
    --to HOST:PORT  the real host (default 127.0.0.1:24680)
    --seed N        the same dice every time
    --report PATH   write what went through as JSON when stopped; without it a line every 5 s says it

Every player who joins through it gets a socket of their own towards the host, so one proxy serves a whole match. Sizes include the 28 bytes of
IP and UDP around each packet. Used by tools/net_link_test.py.
"""
import argparse
import heapq
import json
import random
import selectors
import signal
import socket
import sys
import time

HEADERS = 28
HOLD_BACK_SEC = 0.03


class Way:
    """One direction of one player's connection."""

    def __init__(self):
        self.bytes = self.packets = self.lost = 0
        self.last_out = 0.0
        self.next_spike = self.spike_end = 0.0
        self.first = self.last = 0.0
        self.biggest = 0

    def report(self):
        sec = max(0.001, self.last - self.first)
        return {"bytes": self.bytes, "packets": self.packets, "lost": self.lost, "biggest": self.biggest, "sec": sec, "bytes_per_sec": self.bytes / sec}


class Proxy:
    def __init__(self, args):
        self.args = args
        self.dice = random.Random(args.seed)
        host, port = args.to.rsplit(":", 1)
        self.target = (host, int(port))
        self.selector = selectors.DefaultSelector()
        self.front = self._socket()
        self.front.bind(("127.0.0.1", args.listen))
        self.selector.register(self.front, selectors.EVENT_READ, None)
        self.players = {}  # address: (socket, up, down)
        self.waiting = []
        self.count = 0
        self.began = None

    def _socket(self):
        s = socket.socket(socket.AF_INET, socket.SOCK_DGRAM)
        s.setsockopt(socket.SOL_SOCKET, socket.SO_RCVBUF, 1 << 20)
        s.setblocking(False)
        return s

    def _pass_on(self, data, way, send_by, to, now):
        args = self.args
        way.first = way.first or now
        way.last = now
        way.packets += 1
        way.bytes += len(data) + HEADERS
        way.biggest = max(way.biggest, len(data) + HEADERS)
        cut = args.cut and now - self.began > args.cut
        if cut or self.dice.random() * 100 < args.loss:
            way.lost += 1
            return
        at = max(now + args.ping / 2000 + self.dice.random() * args.jitter / 1000, way.last_out)
        if args.spike and now > way.next_spike:
            way.spike_end = now + (args.ping / 2 + self.dice.uniform(0.5, 1) * args.spike) / 1000 if way.next_spike else 0.0
            way.next_spike = now + self.dice.expovariate(1.0)
        at = max(at, way.spike_end)
        if self.dice.random() * 100 < args.swap:
            at += HOLD_BACK_SEC
        else:
            way.last_out = at
        for _copy in range(2 if self.dice.random() * 100 < args.double else 1):
            self.count += 1
            heapq.heappush(self.waiting, (at, self.count, data, send_by, to))
            at += 0.002

    def _read(self, s, address, now):
        while True:
            try:
                data, sender = s.recvfrom(65536)
            except BlockingIOError:
                return
            except ConnectionError:
                continue  # Nobody listens there (any more).
            self.began = self.began or now
            if address is not None:
                self._pass_on(data, self.players[address][2], self.front, address, now)
                continue
            if sender not in self.players:
                own = self._socket()
                self.players[sender] = (own, Way(), Way())
                self.selector.register(own, selectors.EVENT_READ, sender)
            own, up, _down = self.players[sender]
            self._pass_on(data, up, own, self.target, now)

    def step(self):
        wait = max(0.0, self.waiting[0][0] - time.monotonic()) if self.waiting else 0.5
        for key, _events in self.selector.select(min(wait, 0.5)):
            self._read(key.fileobj, key.data, time.monotonic())
        now = time.monotonic()
        while self.waiting and self.waiting[0][0] <= now:
            _at, _n, data, send_by, to = heapq.heappop(self.waiting)
            try:
                send_by.sendto(data, to)
            except (BlockingIOError, ConnectionError):
                pass

    def report(self):
        return [{"up": up.report(), "down": down.report()} for _s, up, down in self.players.values()]


def main():
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    for name, kind, value in (("ping", float, 100), ("jitter", float, 10), ("loss", float, 0), ("double", float, 0), ("swap", float, 0), ("cut", float, 0), ("spike", float, 0),
                              ("listen", int, 24690), ("to", str, "127.0.0.1:24680"), ("seed", int, None), ("report", str, "")):
        parser.add_argument("--" + name, type=kind, default=value)
    args = parser.parse_args()
    proxy = Proxy(args)
    signal.signal(signal.SIGTERM, lambda *_: sys.exit(0))
    print(f"ping +{args.ping:g} ms, jitter {args.jitter:g} ms, loss {args.loss:g} %: join 127.0.0.1:{args.listen} instead of {args.to}. Ctrl+C ends it.", flush=True)
    shown = time.monotonic()
    try:
        while True:
            proxy.step()
            if not args.report and time.monotonic() - shown > 5:
                shown = time.monotonic()
                for i, way in enumerate(proxy.report()):
                    print("player %d: sends %.1f kB/s, gets %.1f kB/s, lost %d of %d" % (
                        i + 1, way["up"]["bytes_per_sec"] / 1000, way["down"]["bytes_per_sec"] / 1000,
                        way["up"]["lost"] + way["down"]["lost"], way["up"]["packets"] + way["down"]["packets"]), flush=True)
    except KeyboardInterrupt:
        pass
    finally:
        if args.report:
            with open(args.report, "w") as file:
                json.dump(proxy.report(), file)


if __name__ == "__main__":
    main()
