<svg xmlns="http://www.w3.org/2000/svg" width="512" height="512" viewBox="0 0 512 512">
  <title>Joplin</title>
  <desc>Joplin's J in paper on a tile in the main color.</desc>
  <defs>
    <linearGradient id="main" x1="0" y1="0" x2="1" y2="1">
      <stop stop-color="{{ icon_main }}"/>
      <stop offset="1" stop-color="{{ icon_main_end }}"/>
    </linearGradient>
  </defs>
  <rect x="62" y="58" width="388" height="388" rx="88" fill="{{ icon_shadow }}" transform="translate(0 10)"/>
  <rect x="62" y="58" width="388" height="388" rx="88" fill="url(#main)"/>
  <path d="M224 116H372V160H346Q336 160 336 172V300A92 92 0 0 1 152 304Q150 274 180 268T216 296Q218 326 244 326T270 300V172Q270 160 258 160H224Z" fill-rule="evenodd" fill="{{ icon_shadow }}" transform="translate(0 9)"/>
  <path d="M224 116H372V160H346Q336 160 336 172V300A92 92 0 0 1 152 304Q150 274 180 268T216 296Q218 326 244 326T270 300V172Q270 160 258 160H224Z" fill-rule="evenodd" fill="{{ icon_paper }}"/>
</svg>
