<svg xmlns="http://www.w3.org/2000/svg" width="512" height="512" viewBox="0 0 512 512">
  <title>FreeTube</title>
  <desc>FreeTube's F in the main color around a play mark in the highlight, on a paper tile.</desc>
  <defs>
    <linearGradient id="main" x1="0" y1="0" x2="1" y2="1">
      <stop stop-color="{{ icon_main }}"/>
      <stop offset="1" stop-color="{{ icon_main_end }}"/>
    </linearGradient>
  </defs>
  <rect x="62" y="58" width="388" height="388" rx="29" fill="{{ icon_shadow }}" transform="translate(0 10)"/>
  <rect x="62" y="58" width="388" height="388" rx="29" fill="{{ icon_body }}" stroke="{{ icon_edge }}" stroke-width="3"/>
  <path d="M130 122H382V186H194V386H130Z" fill-rule="evenodd" fill="{{ icon_shadow }}" transform="translate(0 7)"/>
  <path d="M130 122H382V186H194V386H130Z" fill-rule="evenodd" fill="url(#main)"/>
  <path d="M236.6 224L358 290L236.6 356Z" fill="{{ icon_shadow }}" stroke="{{ icon_shadow }}" stroke-width="16" stroke-linejoin="round" transform="translate(0 7)"/>
  <path d="M236.6 224L358 290L236.6 356Z" fill="{{ icon_mark }}" stroke="{{ icon_mark }}" stroke-width="16" stroke-linejoin="round"/>
</svg>
