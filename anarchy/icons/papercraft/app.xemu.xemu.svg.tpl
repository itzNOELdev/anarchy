<svg xmlns="http://www.w3.org/2000/svg" width="512" height="512" viewBox="0 0 512 512">
  <title>xemu</title>
  <desc>An X in the highlight on a disc in the main color, ringed in paper.</desc>
  <defs>
    <linearGradient id="main" x1="0" y1="0" x2="1" y2="1">
      <stop stop-color="{{ icon_main }}"/>
      <stop offset="1" stop-color="{{ icon_main_end }}"/>
    </linearGradient>
  </defs>
  <circle cx="256" cy="250" r="194" fill="{{ icon_shadow }}" transform="translate(0 10)"/>
  <circle cx="256" cy="250" r="194" fill="url(#main)"/>
  <circle cx="256" cy="250" r="160" fill="none" stroke="{{ icon_paper }}" stroke-width="10" stroke-linecap="round" stroke-linejoin="round"/>
  <path d="M160 152H226L262 214L306 152H364L292 252L360 348H294L254 286L206 348H148L224 246Z" fill-rule="evenodd" fill="{{ icon_shadow }}" transform="translate(0 8)"/>
  <path d="M160 152H226L262 214L306 152H364L292 252L360 348H294L254 286L206 348H148L224 246Z" fill-rule="evenodd" fill="{{ icon_paper }}"/>
</svg>
