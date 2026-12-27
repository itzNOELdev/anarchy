<svg xmlns="http://www.w3.org/2000/svg" width="512" height="512" viewBox="0 0 512 512">
  <title>PrusaSlicer</title>
  <desc>A disc sliced across, half in the main color and half in orange, on a paper tile.</desc>
  <defs>
    <linearGradient id="main" x1="0" y1="0" x2="1" y2="1">
      <stop stop-color="{{ icon_main }}"/>
      <stop offset="1" stop-color="{{ icon_main_end }}"/>
    </linearGradient>
  </defs>
  <rect x="62" y="58" width="388" height="388" rx="88" fill="{{ icon_shadow }}" transform="translate(0 10)"/>
  <rect x="62" y="58" width="388" height="388" rx="88" fill="{{ icon_body }}" stroke="{{ icon_edge }}" stroke-width="3"/>
  <path d="M160 346A132 132 0 0 1 350 158Z" fill-rule="evenodd" fill="{{ icon_shadow }}" transform="translate(0 8)"/>
  <path d="M160 346A132 132 0 0 1 350 158Z" fill-rule="evenodd" fill="url(#main)"/>
  <path d="M178 368A132 132 0 0 0 368 178Z" fill-rule="evenodd" fill="{{ icon_shadow }}" transform="translate(0 8)"/>
  <path d="M178 368A132 132 0 0 0 368 178Z" fill-rule="evenodd" fill="{{ icon_orange }}"/>
</svg>
