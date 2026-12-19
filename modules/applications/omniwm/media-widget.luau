-- Standalone OmniWM media widget showing only the playback icon in the bar.
local look = require("../lib/look")
local media = require("../lib/media")

function render(ctx)
	local m = media.state(ctx)
	if not m then
		return ui.box({ w = 0, h = 0 })
	end
	local scale = look.scale(ctx)
	local behaviour = { onClick = ui.popout, onRightClick = m.toggle, help = m.help }
	local props = table.clone(behaviour)
	props[1] = look.barGlyph(ctx, { name = m.symbol, size = 14 * scale })
	local button = look.bar(ctx, props)
	for key, value in behaviour do
		button[key] = value
	end
	return button
end

function popout(ctx)
	local m = media.model(ctx)
	return look.mediaPanel and look.mediaPanel(ctx, m)
		or look.panel(ctx, { w = look.width + 28, look.heading("Media"), media.content(ctx, false, nil, m) })
end
