<svg xmlns="http://www.w3.org/2000/svg" width="512" height="512" viewBox="0 0 512 512">
  <title>Trayscale</title>
  <desc>Tailscale's nine dots, five of them lit, on a paper tile.</desc>
  <defs>
    <linearGradient id="main" x1="0" y1="0" x2="1" y2="1">
      <stop stop-color="{{ icon_main }}"/>
      <stop offset="1" stop-color="{{ icon_main_end }}"/>
    </linearGradient>
  </defs>
  <rect x="62" y="58" width="388" height="388" rx="88" fill="{{ icon_shadow }}" transform="translate(0 10)"/>
  <rect x="62" y="58" width="388" height="388" rx="88" fill="{{ icon_paper }}"/>
  <circle cx="160" cy="250" r="34" fill="{{ icon_shadow }}" transform="translate(0 6)"/>
  <circle cx="160" cy="250" r="34" fill="url(#main)"/>
  <circle cx="256" cy="250" r="34" fill="{{ icon_shadow }}" transform="translate(0 6)"/>
  <circle cx="256" cy="250" r="34" fill="url(#main)"/>
  <circle cx="352" cy="250" r="34" fill="{{ icon_shadow }}" transform="translate(0 6)"/>
  <circle cx="352" cy="250" r="34" fill="url(#main)"/>
  <circle cx="256" cy="346" r="34" fill="{{ icon_shadow }}" transform="translate(0 6)"/>
  <circle cx="256" cy="346" r="34" fill="{{ icon_mark }}"/>
  <circle cx="160" cy="154" r="34" fill="{{ icon_ink }}" opacity=".35"/>
  <circle cx="256" cy="154" r="34" fill="{{ icon_ink }}" opacity=".35"/>
  <circle cx="352" cy="154" r="34" fill="{{ icon_ink }}" opacity=".35"/>
  <circle cx="160" cy="346" r="34" fill="{{ icon_ink }}" opacity=".35"/>
  <circle cx="352" cy="346" r="34" fill="{{ icon_ink }}" opacity=".35"/>
</svg>
