<svg xmlns="http://www.w3.org/2000/svg" width="512" height="512" viewBox="0 0 512 512">
  <title>Opera GX</title>
  <desc>Opera GX's ring with a crescent, in the main color and the highlight.</desc>
  <defs>
    <linearGradient id="main" x1="0" y1="0" x2="1" y2="1">
      <stop stop-color="{{ icon_main }}"/>
      <stop offset="1" stop-color="{{ icon_main_end }}"/>
    </linearGradient>
  </defs>
  <circle cx="256" cy="250" r="180" fill="none" stroke="{{ icon_shadow }}" stroke-width="28" stroke-linecap="round" stroke-linejoin="round" transform="translate(0 10)"/>
  <circle cx="256" cy="250" r="180" fill="none" stroke="url(#main)" stroke-width="28" stroke-linecap="round" stroke-linejoin="round"/>
  <path d="M236 90C190 116 162 176 162 250S190 384 236 410C212 372 200 316 200 250S212 128 236 90Z" fill-rule="evenodd" fill="{{ icon_mark }}"/>
  <path d="M278 100C342 118 382 176 382 250S342 382 278 400C322 370 346 316 346 250S322 130 278 100Z" fill-rule="evenodd" fill="{{ icon_shadow }}" transform="translate(0 8)"/>
  <path d="M278 100C342 118 382 176 382 250S342 382 278 400C322 370 346 316 346 250S322 130 278 100Z" fill-rule="evenodd" fill="url(#main)"/>
</svg>
