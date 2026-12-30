class_name DevTools
extends RefCounted
## The one place that says whether the developer tools (sandbox, console) are there. The switch is the saved option
## "Developer tools" (`UserSettings.developer_tools`). A recipe can also be opened by argument; that opens
## the sandbox once and leaves the option alone.


static func is_enabled() -> bool:
	return UserSettings.developer_tools


## `-- --sandbox=<id>`. Null without one, "" for the empty sandbox.
static func get_requested_recipe() -> Variant:
	if CmdArgs.extra.has("sandbox"):
		return CmdArgs.extra["sandbox"]
	return null
