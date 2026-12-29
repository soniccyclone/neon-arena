class_name DevTools
extends RefCounted
## The one place that says whether the developer tools (sandbox, console) are there. The switch is the saved option
## "Developer tools" (`UserSettings.developer_tools`). A recipe can also be opened by link or argument; that opens
## the sandbox once and leaves the option alone.


static func is_enabled() -> bool:
	return UserSettings.developer_tools


## `-- --sandbox=<id>`, or `?sandbox=<id>` in the web build. Null without one, "" for the empty sandbox.
static func get_requested_recipe() -> Variant:
	if CmdArgs.extra.has("sandbox"):
		return CmdArgs.extra["sandbox"]
	if OS.has_feature("web"):
		return JavaScriptBridge.eval("new URLSearchParams(window.location.search).get('sandbox')", true)
	return null
