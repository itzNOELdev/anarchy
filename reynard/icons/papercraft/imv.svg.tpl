<svg xmlns="http://www.w3.org/2000/svg" width="512" height="512" viewBox="0 0 512 512">
  <title>Image Viewer</title>
  <desc>A photo print seen from the front: a pale border around a sky in the main color, two mountains and a sun in the highlight, with a hard shadow.</desc>
  <defs>
    <linearGradient id="main" x1="0" y1="0" x2="1" y2="1">
      <stop stop-color="{{ icon_main }}"/>
      <stop offset="1" stop-color="{{ icon_main_end }}"/>
    </linearGradient>
  </defs>
  <g transform="translate(256 256) scale(1.2) translate(-256 -256)">
    <!-- The print; one hard shadow, as Hype's slides. -->
    <rect x="76" y="100" width="360" height="312" rx="23" fill="{{ icon_shadow }}" transform="translate(0 8)"/>
    <rect x="76" y="100" width="360" height="312" rx="23" fill="{{ icon_paper }}"/>
    <!-- The picture: sky, a far mountain and a near one. -->
    <rect x="100" y="124" width="312" height="264" rx="12" fill="url(#main)"/>
    <g>
      <path d="M412 350.1V376C412 382.6 406.6 388 400 388H189.2L305.7 239.1Q307.7 236.5 311 236.1Q314.3 235.7 316.9 237.7Q317.6 238.2 318.1 238.8L412 350.1Z" fill="{{ icon_ink }}"/>
      <path d="M300.4 388H112C105.4 388 100 382.6 100 376V326.2L178.7 256Q181.2 253.8 184.5 254Q187.8 254.2 190 256.7Q190 256.8 190.1 256.9L300.4 388Z" fill="{{ icon_body }}"/>
    </g>
    <!-- The sun, raised off the sky. -->
    <circle cx="220" cy="186" r="30" fill="{{ icon_shadow }}" transform="translate(0 6)"/>
    <circle cx="220" cy="186" r="30" fill="{{ icon_mark }}"/>
  </g>
</svg>
