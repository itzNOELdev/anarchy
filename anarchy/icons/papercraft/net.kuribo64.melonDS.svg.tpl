<svg xmlns="http://www.w3.org/2000/svg" width="512" height="512" viewBox="0 0 512 512">
  <title>melonDS</title>
  <desc>A slice of melon turned on its corner, with a two-screen console on it.</desc>
  <defs>
    <linearGradient id="main" x1="0" y1="0" x2="1" y2="1">
      <stop stop-color="{{ icon_main }}"/>
      <stop offset="1" stop-color="{{ icon_main_end }}"/>
    </linearGradient>
  </defs>
  <g transform="translate(256 254) scale(1.046) translate(-256 -254)">
    <rect x="108" y="102" width="296" height="296" rx="58" fill="{{ icon_shadow }}" transform="translate(0 10) rotate(45 256 250)"/>
    <rect x="108" y="102" width="296" height="296" rx="58" fill="url(#main)" transform="rotate(45 256 250)"/>
    <rect x="132" y="126" width="248" height="248" rx="44" fill="{{ icon_paper }}" transform="rotate(45 256 250)"/>
    <rect x="146" y="140" width="220" height="220" rx="34" fill="{{ icon_red }}" transform="rotate(45 256 250)"/>
    <path d="M192 146H320Q334 146 334 160V244H178V160Q178 146 192 146Z" fill-rule="evenodd" fill="{{ icon_body }}" stroke="{{ icon_edge }}" stroke-width="3" transform="rotate(-20 256 250)"/>
    <path d="M178 256H334V340Q334 354 320 354H192Q178 354 178 340Z" fill-rule="evenodd" fill="{{ icon_body }}" stroke="{{ icon_edge }}" stroke-width="3" transform="rotate(-20 256 250)"/>
    <rect x="206" y="166" width="100" height="62" rx="6" fill="{{ icon_paper }}" transform="rotate(-20 256 250)"/>
    <rect x="220" y="272" width="72" height="56" rx="6" fill="{{ icon_paper }}" transform="rotate(-20 256 250)"/>
    <circle cx="200" cy="300" r="9" fill="{{ icon_mark }}" transform="rotate(-20 256 250)"/>
    <circle cx="312" cy="300" r="9" fill="{{ icon_orange }}" transform="rotate(-20 256 250)"/>
  </g>
</svg>
