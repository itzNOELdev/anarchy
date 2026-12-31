<svg xmlns="http://www.w3.org/2000/svg" width="512" height="512" viewBox="0 0 512 512">
  <title>Yandex Browser</title>
  <desc>A Y in the main color and the highlight on a paper disc.</desc>
  <defs>
    <linearGradient id="main" x1="0" y1="0" x2="1" y2="1">
      <stop stop-color="{{ icon_main }}"/>
      <stop offset="1" stop-color="{{ icon_main_end }}"/>
    </linearGradient>
  </defs>
  <circle cx="256" cy="250" r="194" fill="{{ icon_shadow }}" transform="translate(0 10)"/>
  <circle cx="256" cy="250" r="194" fill="{{ icon_body }}" stroke="{{ icon_edge }}" stroke-width="3"/>
  <path d="M172 148L256 268V372" fill="none" stroke="{{ icon_shadow }}" stroke-width="58" stroke-linecap="round" stroke-linejoin="round" transform="translate(0 9)"/>
  <path d="M172 148L256 268V372" fill="none" stroke="url(#main)" stroke-width="58" stroke-linecap="round" stroke-linejoin="round"/>
  <path d="M340 148L256 268" fill="none" stroke="{{ icon_shadow }}" stroke-width="58" stroke-linecap="round" stroke-linejoin="round" transform="translate(0 9)"/>
  <path d="M340 148L256 268" fill="none" stroke="{{ icon_mark }}" stroke-width="58" stroke-linecap="round" stroke-linejoin="round"/>
  <circle cx="256" cy="268" r="29" fill="url(#main)"/>
</svg>
