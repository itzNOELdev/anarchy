<svg xmlns="http://www.w3.org/2000/svg" width="512" height="512" viewBox="0 0 512 512">
  <title>chiaki-ng</title>
  <desc>A triangle with a face under three waves of signal, in paper on a tile in the main color.</desc>
  <defs>
    <linearGradient id="main" x1="0" y1="0" x2="1" y2="1">
      <stop stop-color="{{ icon_main }}"/>
      <stop offset="1" stop-color="{{ icon_main_end }}"/>
    </linearGradient>
  </defs>
  <rect x="62" y="58" width="388" height="388" rx="88" fill="{{ icon_shadow }}" transform="translate(0 10)"/>
  <rect x="62" y="58" width="388" height="388" rx="88" fill="url(#main)"/>
  <path d="M256 204L148 376H364Z" fill="none" stroke="{{ icon_shadow }}" stroke-width="26" stroke-linecap="round" stroke-linejoin="round" transform="translate(0 8)"/>
  <path d="M256 204L148 376H364Z" fill="none" stroke="{{ icon_paper }}" stroke-width="26" stroke-linecap="round" stroke-linejoin="round"/>
  <rect x="226" y="290" width="16" height="40" rx="8" fill="{{ icon_contrast }}"/>
  <rect x="270" y="290" width="16" height="40" rx="8" fill="{{ icon_contrast }}"/>
  <path d="M211.9 186.4A52 52 0 0 1 300.1 186.4" fill="none" stroke="{{ icon_shadow }}" stroke-width="18" stroke-linecap="round" stroke-linejoin="round" transform="translate(0 6)"/>
  <path d="M211.9 186.4A52 52 0 0 1 300.1 186.4" fill="none" stroke="{{ icon_mark }}" stroke-width="18" stroke-linecap="round" stroke-linejoin="round"/>
  <path d="M178 165.2A92 92 0 0 1 334 165.2" fill="none" stroke="{{ icon_shadow }}" stroke-width="18" stroke-linecap="round" stroke-linejoin="round" transform="translate(0 6)"/>
  <path d="M178 165.2A92 92 0 0 1 334 165.2" fill="none" stroke="{{ icon_paper }}" stroke-width="18" stroke-linecap="round" stroke-linejoin="round"/>
</svg>
