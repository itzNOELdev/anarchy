<svg xmlns="http://www.w3.org/2000/svg" width="512" height="512" viewBox="0 0 512 512">
  <title>Document Scanner</title>
  <desc>A scanner with its glass in the main color and a sheet of paper coming off it.</desc>
  <defs>
    <linearGradient id="main" x1="0" y1="0" x2="1" y2="1">
      <stop stop-color="{{ icon_main }}"/>
      <stop offset="1" stop-color="{{ icon_main_end }}"/>
    </linearGradient>
  </defs>
  <rect x="90" y="58" width="332" height="384" rx="32" fill="{{ icon_shadow }}" transform="translate(0 10)"/>
  <rect x="90" y="58" width="332" height="384" rx="32" fill="{{ icon_body }}" stroke="{{ icon_edge }}" stroke-width="3"/>
  <rect x="122" y="90" width="268" height="320" rx="10" fill="url(#main)"/>
  <rect x="122" y="90" width="268" height="34" rx="10" fill="{{ icon_paper }}" opacity=".5"/>
  <rect x="122" y="226" width="268" height="14" fill="{{ icon_mark }}"/>
  <path d="M122 240H390V340L322 410H132Q122 410 122 400Z" fill-rule="evenodd" fill="{{ icon_paper }}"/>
  <path d="M390 340L322 410V352Q322 340 334 340Z" fill-rule="evenodd" fill="{{ icon_ink }}"/>
  <rect x="154" y="274" width="170" height="14" rx="7" fill="{{ icon_ink }}" opacity=".6"/>
  <rect x="154" y="306" width="116" height="14" rx="7" fill="{{ icon_ink }}" opacity=".6"/>
</svg>
