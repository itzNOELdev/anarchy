<svg xmlns="http://www.w3.org/2000/svg" width="512" height="512" viewBox="0 0 512 512">
  <title>Quadra</title>
  <desc>Squares turned inside one another, in paper on a tilted tile in the main color.</desc>
  <defs>
    <linearGradient id="main" x1="0" y1="0" x2="1" y2="1">
      <stop stop-color="{{ icon_main }}"/>
      <stop offset="1" stop-color="{{ icon_main_end }}"/>
    </linearGradient>
  </defs>
  <rect x="82" y="76" width="348" height="348" rx="26" fill="{{ icon_shadow }}" transform="translate(0 10) rotate(-12 256 250)"/>
  <rect x="82" y="76" width="348" height="348" rx="26" fill="url(#main)" transform="rotate(-12 256 250)"/>
  <path d="M120 128L360 104L398 366L144 398ZM142 148L162 376L374 350L344 126Z" fill-rule="evenodd" fill="{{ icon_paper }}"/>
  <path d="M206 118L390 242L292 390L128 260ZM212 144L152 258L288 364L364 246Z" fill-rule="evenodd" fill="{{ icon_paper }}"/>
  <rect x="218" y="212" width="76" height="76" rx="8" fill="{{ icon_shadow }}" transform="translate(0 7) rotate(-12 256 250)"/>
  <rect x="218" y="212" width="76" height="76" rx="8" fill="{{ icon_mark }}" transform="rotate(-12 256 250)"/>
</svg>
