class_name SaveThumbnail
extends RefCounted
## The frame a save slot shows (G-1163): the last frame the viewport drew, read back from the GPU.
##
## On the Mobile and Forward+ renderers the read-back is asynchronous
## (`RenderingDevice.texture_get_data_async`): the copy is queued now and `done` is called a frame or
## two later on the main thread, so the main thread never waits for the GPU. On the Compatibility
## renderer (and when the frame's format is not plain 8-bit RGBA) it falls back to
## `ViewportTexture.get_image()`, which waits for the GPU (measured in the report of G-1163).
## Called from a signal handler, the frame read is the one drawn before the handler ran, so a dialog
## the handler is about to open is not in it.

## Milliseconds the last capture spent on the main thread (both paths), for the budget measurement.
static var last_ms := 0.0
## Which path the last capture took: "async", "sync", "skipped" or "none".
static var last_path := "none"
## Largest frame (pixels) read synchronously when the moment is not calm (an autosave in play):
## measured 0.8-2.8 ms for a 915x412 frame on the Compatibility renderer (7 Dec, desktop GPU) and
## 5-11 ms at 3660x1648. A bigger frame gives the autosave no picture rather than a stall.
const SYNC_MAX_PIXELS := 1000000


## Read `viewport`'s last frame and call `done(frame: Variant)`: an `Image` (the synchronous path), a
## Dictionary {rgba: PackedByteArray, w, h} (the asynchronous path: the image is built on the save's
## worker thread, not here, which would copy the whole frame on the main thread), or null when there
## is none (headless). `calm`: the game is paused or held, so a synchronous read (which waits for the
## GPU) may take as long as it needs; otherwise a synchronous read is done only for frames up to
## SYNC_MAX_PIXELS.
static func capture(viewport: Viewport, done: Callable, calm: bool = false) -> void:
	var t0 := Time.get_ticks_usec()
	# Headless (tests, servers) draws nothing: reading its texture only costs time (31.7 ms in the game).
	if viewport == null or viewport.get_texture() == null or DisplayServer.get_name() == "headless":
		last_path = "none"
		last_ms = 0.0
		done.call(null)
		return
	var rd := RenderingServer.get_rendering_device()
	if rd != null:
		var rid := RenderingServer.texture_get_rd_texture(viewport.get_texture().get_rid())
		if rid.is_valid():
			var fmt := rd.texture_get_format(rid)
			if fmt != null and (fmt.format == RenderingDevice.DATA_FORMAT_R8G8B8A8_UNORM or fmt.format == RenderingDevice.DATA_FORMAT_R8G8B8A8_SRGB):
				var w := int(fmt.width)
				var h := int(fmt.height)
				var e := rd.texture_get_data_async(rid, 0, func(bytes: PackedByteArray) -> void:
					done.call({"rgba": bytes, "w": w, "h": h} if bytes.size() == w * h * 4 else null))
				if e == OK:
					last_path = "async"
					last_ms = (Time.get_ticks_usec() - t0) / 1000.0
					return
	var px := viewport.get_texture().get_size()
	if not calm and px.x * px.y > SYNC_MAX_PIXELS:
		last_path = "skipped"
		last_ms = (Time.get_ticks_usec() - t0) / 1000.0
		done.call(null)
		return
	var frame := viewport.get_texture().get_image()
	last_path = "sync"
	last_ms = (Time.get_ticks_usec() - t0) / 1000.0
	done.call(frame if frame != null and not frame.is_empty() else null)
