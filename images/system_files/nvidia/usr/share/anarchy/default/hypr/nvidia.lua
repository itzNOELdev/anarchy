local display = os.getenv("ANARCHY_HW_NVIDIA_DISPLAY") or "/usr/libexec/anarchy/hw-nvidia-display"

-- GTK 4.16+ defaults to the Vulkan renderer, which leaves GTK4 apps
-- as blank windows or crashing on NVIDIA machines, most reliably when
-- GTK's Vulkan device isn't the GPU Hyprland composites on.
hl.env("GSK_RENDERER", "gl")

-- Mink *-nvidia images ship the open-kernel GSP driver (620+).
hl.env("NVD_BACKEND", "direct")

-- On hybrid laptops the display is wired to the iGPU, so forcing NVIDIA's
-- VA-API/GLX drivers globally breaks Chromium-based browsers (black video).
-- Only apply those when NVIDIA actually drives the display.
if o.shell_succeeds(o.shell_quote(display)) then
  hl.env("LIBVA_DRIVER_NAME", "nvidia")
  hl.env("__GLX_VENDOR_LIBRARY_NAME", "nvidia")
end
