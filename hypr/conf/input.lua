hl.config({
	input = {
		kb_layout = "us",
		kb_variant = "",
		kb_model = "",
		kb_options = "",
		kb_rules = "",

		follow_mouse = 1,
		sensitivity = 0.4,

		touchpad = {
			natural_scroll = true,
			scroll_factor = 0.4,
		},
	},

	binds = {
		allow_workspace_cycles = true,
	},

	-- Software cursor. With hardware cursors some GPUs/drivers (NVIDIA, VMs,
	-- some AMD/Intel setups) only show the pointer while it moves and it
	-- vanishes as soon as it stops. To try hardware cursors on a machine where
	-- they work, put this in user-settings.lua:
	--   hl.config({ cursor = { no_hardware_cursors = 2 } })
	cursor = {
		no_hardware_cursors = 1,
		inactive_timeout = 0,
	},

	xwayland = {
		force_zero_scaling = true,
	},
})

hl.gesture({
	fingers = 3,
	direction = "horizontal",
	action = "workspace",
})
