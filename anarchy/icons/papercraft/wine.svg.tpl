<svg xmlns="http://www.w3.org/2000/svg" width="512" height="512" viewBox="0 0 512 512">
  <title>Wine</title>
  <desc>Wine's tilted glass, half full, in the theme's colors, with a hard shadow.</desc>
  <defs>
    <linearGradient id="main" x1="0" y1="0" x2="1" y2="1">
      <stop stop-color="{{ icon_main }}"/>
      <stop offset="1" stop-color="{{ icon_main_end }}"/>
    </linearGradient>
    <clipPath id="bowl"><path d="M176 100H336Q350 176 334 224Q312 268 256 268Q200 268 178 224Q162 176 176 100Z"/></clipPath>
  </defs>
  <g transform="translate(256 256) scale(1.2) translate(-256 -256)">
    <g transform="rotate(14 256 256)">
      <path d="M160 76H352Q372 180 352 236Q328 288 276 296V396H330Q346 396 346 412Q346 428 330 428H182Q166 428 166 412Q166 396 182 396H236V296Q184 288 160 236Q140 180 160 76Z" fill="{{ icon_shadow }}" transform="rotate(-14 256 256) translate(0 9) rotate(14 256 256)"/>
      <path d="M160 76H352Q372 180 352 236Q328 288 276 296V396H330Q346 396 346 412Q346 428 330 428H182Q166 428 166 412Q166 396 182 396H236V296Q184 288 160 236Q140 180 160 76Z" fill="url(#main)"/>
      <path d="M176 100H336Q350 176 334 224Q312 268 256 268Q200 268 178 224Q162 176 176 100Z" fill="{{ icon_paper }}"/>
      <g clip-path="url(#bowl)"><path d="M120 170L400 100V290H120Z" fill="{{ icon_red }}" transform="translate(0 28)"/></g>
    </g>
  </g>
</svg>
