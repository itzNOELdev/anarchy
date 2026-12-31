<svg xmlns="http://www.w3.org/2000/svg" width="512" height="512" viewBox="0 0 512 512">
  <title>Clocks</title>
  <desc>A dark clock face in a paper ring, its hands in paper, the main color and the highlight.</desc>
  <defs>
    <linearGradient id="main" x1="0" y1="0" x2="1" y2="1">
      <stop stop-color="{{ icon_main }}"/>
      <stop offset="1" stop-color="{{ icon_main_end }}"/>
    </linearGradient>
  </defs>
  <circle cx="256" cy="250" r="194" fill="{{ icon_shadow }}" transform="translate(0 10)"/>
  <circle cx="256" cy="250" r="194" fill="{{ icon_paper }}"/>
  <circle cx="256" cy="250" r="158" fill="{{ icon_body }}" stroke="{{ icon_edge }}" stroke-width="3"/>
  <path d="M256 116V136M256 364V384M122 250H142M370 250H390" fill="none" stroke="{{ icon_ink }}" stroke-width="12" stroke-linecap="round" stroke-linejoin="round"/>
  <path d="M256 250L180 170" fill="none" stroke="{{ icon_shadow }}" stroke-width="22" stroke-linecap="round" stroke-linejoin="round" transform="translate(0 6)"/>
  <path d="M256 250L180 170" fill="none" stroke="{{ icon_paper }}" stroke-width="22" stroke-linecap="round" stroke-linejoin="round"/>
  <path d="M256 250L342 148" fill="none" stroke="{{ icon_shadow }}" stroke-width="18" stroke-linecap="round" stroke-linejoin="round" transform="translate(0 6)"/>
  <path d="M256 250L342 148" fill="none" stroke="url(#main)" stroke-width="18" stroke-linecap="round" stroke-linejoin="round"/>
  <path d="M256 270L216 356" fill="none" stroke="{{ icon_shadow }}" stroke-width="9" stroke-linecap="round" stroke-linejoin="round" transform="translate(0 5)"/>
  <path d="M256 270L216 356" fill="none" stroke="{{ icon_mark }}" stroke-width="9" stroke-linecap="round" stroke-linejoin="round"/>
  <circle cx="256" cy="250" r="20" fill="{{ icon_paper }}"/>
</svg>
