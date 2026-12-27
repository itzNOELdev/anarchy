<svg xmlns="http://www.w3.org/2000/svg" width="512" height="512" viewBox="0 0 512 512">
  <title>OpenCode</title>
  <desc>OpenCode's frame cut into a tile in the main color, its lower half filled.</desc>
  <defs>
    <linearGradient id="main" x1="0" y1="0" x2="1" y2="1">
      <stop stop-color="{{ icon_main }}"/>
      <stop offset="1" stop-color="{{ icon_main_end }}"/>
    </linearGradient>
  </defs>
  <rect x="62" y="58" width="388" height="388" rx="88" fill="{{ icon_shadow }}" transform="translate(0 10)"/>
  <rect x="62" y="58" width="388" height="388" rx="88" fill="url(#main)"/>
  <path d="M16.195 5.695H7.805V18.305H16.195ZM20.391 22.5H3.609V1.5H20.391Z" fill="{{ icon_on_main }}" transform="translate(111 105) scale(12.083)"/>
  <rect x="205" y="230" width="102" height="96" fill="{{ icon_on_main }}" opacity=".45"/>
</svg>
