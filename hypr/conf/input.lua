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

-- PlayStation controller touchpads get their own pointer speed (-1 to 1), as
-- the one from Settings is tuned for the mouse. Names differ by model and by
-- Bluetooth or USB.
for _, name in ipairs({
	"wireless-controller-touchpad",
	"sony-computer-entertainment-wireless-controller-touchpad",
	"sony-interactive-entertainment-wireless-controller-touchpad",
	"dualsense-wireless-controller-touchpad",
	"sony-interactive-entertainment-dualsense-wireless-controller-touchpad",
}) do
	hl.device({ name = name, sensitivity = -0.2 })
end

hl.gesture({
	fingers = 3,
	direction = "horizontal",
	action = "workspace",
})
