<svg xmlns="http://www.w3.org/2000/svg" width="512" height="512" viewBox="0 0 512 512">
  <title>PeaZip</title>
  <desc>A pea pod in the main color with three peas in paper.</desc>
  <defs>
    <linearGradient id="main" x1="0" y1="0" x2="1" y2="1">
      <stop stop-color="{{ icon_main }}"/>
      <stop offset="1" stop-color="{{ icon_main_end }}"/>
    </linearGradient>
  </defs>
  <g transform="translate(256 250) scale(1.12) translate(-256 -250)">
    <path d="M78 428C54 270 184 74 434 72C458 232 328 426 78 428Z" fill-rule="evenodd" fill="{{ icon_shadow }}" transform="translate(0 10)"/>
    <path d="M78 428C54 270 184 74 434 72C458 232 328 426 78 428Z" fill-rule="evenodd" fill="url(#main)"/>
    <path d="M108 398C104 280 212 118 404 102C396 230 300 386 108 398Z" fill-rule="evenodd" fill="{{ icon_shadow }}" opacity=".35"/>
    <circle cx="256" cy="250" r="58" fill="{{ icon_shadow }}" transform="translate(0 8)"/>
    <circle cx="256" cy="250" r="58" fill="{{ icon_paper }}"/>
    <circle cx="348" cy="160" r="40" fill="{{ icon_shadow }}" transform="translate(0 8)"/>
    <circle cx="348" cy="160" r="40" fill="{{ icon_paper }}"/>
    <circle cx="164" cy="340" r="40" fill="{{ icon_shadow }}" transform="translate(0 8)"/>
    <circle cx="164" cy="340" r="40" fill="{{ icon_paper }}"/>
    <circle cx="256" cy="250" r="26" fill="{{ icon_mark }}"/>
    <circle cx="348" cy="160" r="17" fill="{{ icon_mark }}"/>
    <circle cx="164" cy="340" r="17" fill="{{ icon_mark }}"/>
  </g>
</svg>
