<svg xmlns="http://www.w3.org/2000/svg" width="512" height="512" viewBox="0 0 512 512">
  <title>Krita</title>
  <desc>A color wheel with a brush lying across it.</desc>
  <defs>
    <linearGradient id="main" x1="0" y1="0" x2="1" y2="1">
      <stop stop-color="{{ icon_main }}"/>
      <stop offset="1" stop-color="{{ icon_main_end }}"/>
    </linearGradient>
  </defs>
  <circle cx="256" cy="250" r="194" fill="{{ icon_shadow }}" transform="translate(0 10)"/>
  <circle cx="256" cy="250" r="194" fill="{{ icon_body }}" stroke="{{ icon_edge }}" stroke-width="3"/>
  <path d="M256 250L256 82A168 168 0 0 1 424 250Z" fill="url(#main)"/>
  <path d="M256 250L424 250A168 168 0 0 1 256 418Z" fill="{{ icon_mark }}"/>
  <path d="M256 250L256 418A168 168 0 0 1 88 250Z" fill="{{ icon_orange }}"/>
  <path d="M256 250L88 250A168 168 0 0 1 256 82Z" fill="{{ icon_red }}"/>
  <circle cx="256" cy="250" r="58" fill="{{ icon_paper }}"/>
  <path d="M58 66C70 48 92 46 104 62L286 250L244 290L62 104C52 92 50 78 58 66Z" fill-rule="evenodd" fill="{{ icon_shadow }}" transform="translate(0 8)"/>
  <path d="M58 66C70 48 92 46 104 62L286 250L244 290L62 104C52 92 50 78 58 66Z" fill-rule="evenodd" fill="{{ icon_paper }}"/>
  <path d="M244 290L286 250L322 270L272 326Z" fill-rule="evenodd" fill="{{ icon_ink }}"/>
  <path d="M272 326C268 298 298 262 326 274C360 290 338 348 384 372C338 390 282 376 272 326Z" fill-rule="evenodd" fill="{{ icon_shadow }}" transform="translate(0 8)"/>
  <path d="M272 326C268 298 298 262 326 274C360 290 338 348 384 372C338 390 282 376 272 326Z" fill-rule="evenodd" fill="{{ icon_on_paper }}"/>
</svg>
