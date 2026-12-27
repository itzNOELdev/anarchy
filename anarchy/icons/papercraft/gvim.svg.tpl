<svg xmlns="http://www.w3.org/2000/svg" width="512" height="512" viewBox="0 0 512 512">
  <title>GVim</title>
  <desc>Vim's V cut into a diamond in the main color.</desc>
  <defs>
    <linearGradient id="main" x1="0" y1="0" x2="1" y2="1">
      <stop stop-color="{{ icon_main }}"/>
      <stop offset="1" stop-color="{{ icon_main_end }}"/>
    </linearGradient>
  </defs>
  <g transform="translate(256 254) scale(1.024) translate(-256 -254)">
    <rect x="112" y="106" width="288" height="288" rx="34" fill="{{ icon_shadow }}" transform="translate(0 10) rotate(45 256 250)"/>
    <rect x="112" y="106" width="288" height="288" rx="34" fill="url(#main)" transform="rotate(45 256 250)"/>
    <path d="M155 159H240V188H224V266L293 188H272V159H358V188L229 348H190V188H155Z" fill-rule="evenodd" fill="{{ icon_on_main }}"/>
  </g>
</svg>
