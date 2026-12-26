<svg xmlns="http://www.w3.org/2000/svg" width="512" height="512" viewBox="0 0 512 512">
  <title>Trash</title>
  <desc>A bin with its lid on, each piece with a hard shadow, on a transparent background.</desc>
  <defs>
    <linearGradient id="main" x1="0" y1="0" x2="1" y2="1">
      <stop stop-color="{{ icon_main }}"/>
      <stop offset="1" stop-color="{{ icon_main_end }}"/>
    </linearGradient>
  </defs>
  <g transform="translate(256 256) scale(1.2) translate(-256 -258)">
  <!-- The bin, narrowing to its foot, with three ribs. -->
  <path d="M116 178H396L374 404Q372 424 352 424H160Q140 424 138 404Z" fill="{{ icon_shadow }}" transform="translate(0 8)"/>
  <path d="M116 178H396L374 404Q372 424 352 424H160Q140 424 138 404Z" fill="url(#main)"/>
  <path d="M190 226L198 376M256 226V376M322 226L314 376" fill="none" stroke="{{ icon_shadow }}" stroke-width="16" stroke-linecap="round" opacity=".4"/>
  <!-- The lid and its handle. -->
  <path d="M204 142V118Q204 96 226 96H286Q308 96 308 118V142" fill="none" stroke="{{ icon_shadow }}" stroke-width="22" transform="translate(0 6)"/>
  <path d="M204 142V118Q204 96 226 96H286Q308 96 308 118V142" fill="none" stroke="{{ icon_mark }}" stroke-width="22"/>
  <rect x="92" y="136" width="328" height="48" rx="16" fill="{{ icon_shadow }}" transform="translate(0 8)"/>
  <rect x="92" y="136" width="328" height="48" rx="16" fill="{{ icon_mark }}"/>
  </g>
</svg>
