<svg xmlns="http://www.w3.org/2000/svg" width="512" height="512" viewBox="0 0 512 512">
  <title>Bambu Studio</title>
  <desc>Bambu Lab's four panels on a tile in the main color.</desc>
  <defs>
    <linearGradient id="main" x1="0" y1="0" x2="1" y2="1">
      <stop stop-color="{{ icon_main }}"/>
      <stop offset="1" stop-color="{{ icon_main_end }}"/>
    </linearGradient>
  </defs>
  <rect x="62" y="58" width="388" height="388" rx="88" fill="{{ icon_shadow }}" transform="translate(0 10)"/>
  <rect x="62" y="58" width="388" height="388" rx="88" fill="url(#main)"/>
  <path d="M152 126H244V260L152 220ZM152 246L244 286V380H152ZM268 126H360V204L268 244ZM268 270L360 230V380H268Z" fill-rule="evenodd" fill="{{ icon_on_main }}"/>
</svg>
