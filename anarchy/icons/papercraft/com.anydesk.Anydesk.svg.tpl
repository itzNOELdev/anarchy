<svg xmlns="http://www.w3.org/2000/svg" width="512" height="512" viewBox="0 0 512 512">
  <title>AnyDesk</title>
  <desc>AnyDesk's diamond and arrow in paper on a tile in the main color.</desc>
  <defs>
    <linearGradient id="main" x1="0" y1="0" x2="1" y2="1">
      <stop stop-color="{{ icon_main }}"/>
      <stop offset="1" stop-color="{{ icon_main_end }}"/>
    </linearGradient>
  </defs>
  <rect x="62" y="58" width="388" height="388" rx="88" fill="{{ icon_shadow }}" transform="translate(0 10)"/>
  <rect x="62" y="58" width="388" height="388" rx="88" fill="url(#main)"/>
  <rect x="124" y="184" width="136" height="136" rx="6" fill="{{ icon_shadow }}" transform="translate(0 9) rotate(45 192 252)"/>
  <rect x="124" y="184" width="136" height="136" rx="6" fill="{{ icon_paper }}" transform="rotate(45 192 252)"/>
  <path d="M262 156H318L414 252L318 348H262L358 252Z" fill-rule="evenodd" fill="{{ icon_shadow }}" transform="translate(0 9)"/>
  <path d="M262 156H318L414 252L318 348H262L358 252Z" fill-rule="evenodd" fill="{{ icon_paper }}"/>
</svg>
