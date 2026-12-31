<svg xmlns="http://www.w3.org/2000/svg" width="512" height="512" viewBox="0 0 512 512">
  <title>Filelight</title>
  <desc>Rings of a disk's folders, in the main color, paper and the highlight.</desc>
  <defs>
    <linearGradient id="main" x1="0" y1="0" x2="1" y2="1">
      <stop stop-color="{{ icon_main }}"/>
      <stop offset="1" stop-color="{{ icon_main_end }}"/>
    </linearGradient>
  </defs>
  <circle cx="256" cy="250" r="70" fill="none" stroke="{{ icon_shadow }}" stroke-width="54" stroke-linecap="round" stroke-linejoin="round" transform="translate(0 9)"/>
  <circle cx="256" cy="250" r="70" fill="none" stroke="url(#main)" stroke-width="54" stroke-linecap="round" stroke-linejoin="round"/>
  <path d="M126 250A130 130 0 1 1 256 380" fill="none" stroke="{{ icon_shadow }}" stroke-width="44" stroke-linecap="butt" stroke-linejoin="round" transform="translate(0 8)"/>
  <path d="M126 250A130 130 0 1 1 256 380" fill="none" stroke="{{ icon_paper }}" stroke-width="44" stroke-linecap="butt" stroke-linejoin="round"/>
  <path d="M78 250A178 178 0 0 1 256 72" fill="none" stroke="{{ icon_shadow }}" stroke-width="32" stroke-linecap="butt" stroke-linejoin="round" transform="translate(0 8)"/>
  <path d="M78 250A178 178 0 0 1 256 72" fill="none" stroke="{{ icon_mark }}" stroke-width="32" stroke-linecap="butt" stroke-linejoin="round"/>
  <path d="M434 250A178 178 0 0 1 256 428" fill="none" stroke="{{ icon_shadow }}" stroke-width="32" stroke-linecap="butt" stroke-linejoin="round" transform="translate(0 8)"/>
  <path d="M434 250A178 178 0 0 1 256 428" fill="none" stroke="{{ icon_ink }}" stroke-width="32" stroke-linecap="butt" stroke-linejoin="round"/>
</svg>
