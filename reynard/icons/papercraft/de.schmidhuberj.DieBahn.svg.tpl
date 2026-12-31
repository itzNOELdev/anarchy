<svg xmlns="http://www.w3.org/2000/svg" width="512" height="512" viewBox="0 0 512 512">
  <title>Railway</title>
  <desc>The nose of a train in paper with a stripe in the main color.</desc>
  <defs>
    <linearGradient id="main" x1="0" y1="0" x2="1" y2="1">
      <stop stop-color="{{ icon_main }}"/>
      <stop offset="1" stop-color="{{ icon_main_end }}"/>
    </linearGradient>
  </defs>
  <rect x="60" y="400" width="392" height="26" rx="13" fill="{{ icon_shadow }}" transform="translate(0 8)"/>
  <rect x="60" y="400" width="392" height="26" rx="13" fill="{{ icon_ink }}"/>
  <path d="M50 110H282C340 110 376 148 402 206L446 312Q462 366 420 386H50Z" fill-rule="evenodd" fill="{{ icon_shadow }}" transform="translate(0 10)"/>
  <path d="M50 110H282C340 110 376 148 402 206L446 312Q462 366 420 386H50Z" fill-rule="evenodd" fill="{{ icon_paper }}"/>
  <path d="M50 160H304C332 164 350 196 366 236H50Z" fill-rule="evenodd" fill="{{ icon_body }}" stroke="{{ icon_edge }}" stroke-width="3"/>
  <path d="M50 290H437L446 312Q450 326 450 338H50Z" fill-rule="evenodd" fill="url(#main)"/>
  <circle cx="414" cy="270" r="15" fill="{{ icon_mark }}"/>
  <path d="M140 160V236M230 160V236" fill="none" stroke="{{ icon_ink }}" stroke-width="10" stroke-linecap="round" stroke-linejoin="round"/>
</svg>
