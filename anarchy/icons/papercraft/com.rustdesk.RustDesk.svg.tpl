<svg xmlns="http://www.w3.org/2000/svg" width="512" height="512" viewBox="0 0 512 512">
  <title>RustDesk</title>
  <desc>RustDesk's two hooks in the main color and the highlight, on a paper tile.</desc>
  <defs>
    <linearGradient id="main" x1="0" y1="0" x2="1" y2="1">
      <stop stop-color="{{ icon_main }}"/>
      <stop offset="1" stop-color="{{ icon_main_end }}"/>
    </linearGradient>
  </defs>
  <rect x="62" y="58" width="388" height="388" rx="88" fill="{{ icon_shadow }}" transform="translate(0 10)"/>
  <rect x="62" y="58" width="388" height="388" rx="88" fill="{{ icon_body }}" stroke="{{ icon_edge }}" stroke-width="3"/>
  <path d="M308 126A136 136 0 0 0 158 346L190 314A92 92 0 0 1 290 168Z" fill-rule="evenodd" fill="{{ icon_shadow }}" transform="translate(0 8)"/>
  <path d="M308 126A136 136 0 0 0 158 346L190 314A92 92 0 0 1 290 168Z" fill-rule="evenodd" fill="url(#main)"/>
  <path d="M204 378A136 136 0 0 0 354 158L322 190A92 92 0 0 1 222 336Z" fill-rule="evenodd" fill="{{ icon_shadow }}" transform="translate(0 8)"/>
  <path d="M204 378A136 136 0 0 0 354 158L322 190A92 92 0 0 1 222 336Z" fill-rule="evenodd" fill="{{ icon_mark }}"/>
</svg>
