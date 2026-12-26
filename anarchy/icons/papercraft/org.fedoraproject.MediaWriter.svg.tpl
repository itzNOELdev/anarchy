<svg xmlns="http://www.w3.org/2000/svg" width="512" height="512" viewBox="0 0 512 512">
  <title>Fedora Media Writer</title>
  <desc>A USB stick in the main color with Fedora's mark on it and a paper plug, each piece with a hard shadow.</desc>
  <defs>
    <linearGradient id="main" x1="0" y1="0" x2="1" y2="1">
      <stop stop-color="{{ icon_main }}"/>
      <stop offset="1" stop-color="{{ icon_main_end }}"/>
    </linearGradient>
  </defs>
  <g transform="translate(256 256) scale(1.2) translate(-256 -256)">
    <rect x="172" y="330" width="120" height="108" rx="12" fill="{{ icon_shadow }}" transform="translate(0 8)"/>
    <rect x="172" y="330" width="120" height="108" rx="12" fill="{{ icon_paper }}"/>
    <rect x="194" y="398" width="28" height="18" rx="4" fill="{{ icon_ink }}"/>
    <rect x="242" y="398" width="28" height="18" rx="4" fill="{{ icon_ink }}"/>
    <path d="M112 214A144 144 0 1 1 256 358H136Q112 358 112 334Z" fill="{{ icon_shadow }}" transform="translate(0 10)"/>
    <path d="M112 214A144 144 0 1 1 256 358H136Q112 358 112 334Z" fill="url(#main)"/>
    <g fill="none" stroke-width="30" stroke-linecap="round" stroke-linejoin="round">
      <path d="M318 158A34 34 0 0 0 250 158V256A40 40 0 1 1 210 216H296" stroke="{{ icon_shadow }}" transform="translate(0 7)"/>
      <path d="M318 158A34 34 0 0 0 250 158V256A40 40 0 1 1 210 216H296" stroke="{{ icon_paper }}"/>
    </g>
  </g>
</svg>
