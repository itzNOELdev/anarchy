<svg xmlns="http://www.w3.org/2000/svg" width="512" height="512" viewBox="0 0 512 512">
  <title>Steam Link</title>
  <desc>A game controller in the main color on a paper disc, on a dark tile.</desc>
  <defs>
    <linearGradient id="main" x1="0" y1="0" x2="1" y2="1">
      <stop stop-color="{{ icon_main }}"/>
      <stop offset="1" stop-color="{{ icon_main_end }}"/>
    </linearGradient>
  </defs>
  <rect x="62" y="58" width="388" height="388" rx="88" fill="{{ icon_shadow }}" transform="translate(0 10)"/>
  <rect x="62" y="58" width="388" height="388" rx="88" fill="{{ icon_body }}" stroke="{{ icon_edge }}" stroke-width="3"/>
  <circle cx="256" cy="252" r="142" fill="{{ icon_shadow }}" transform="translate(0 8)"/>
  <circle cx="256" cy="252" r="142" fill="{{ icon_paper }}"/>
  <path d="M196 180H316C360 180 376 262 378 304C378 338 346 340 330 316L314 290H198L182 316C166 340 134 338 134 304C136 262 152 180 196 180Z" fill-rule="evenodd" fill="{{ icon_shadow }}" transform="translate(0 7)"/>
  <path d="M196 180H316C360 180 376 262 378 304C378 338 346 340 330 316L314 290H198L182 316C166 340 134 338 134 304C136 262 152 180 196 180Z" fill-rule="evenodd" fill="url(#main)"/>
  <circle cx="200" cy="232" r="20" fill="{{ icon_paper }}"/>
  <circle cx="312" cy="232" r="20" fill="{{ icon_paper }}"/>
</svg>
