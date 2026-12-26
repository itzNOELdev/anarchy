<svg xmlns="http://www.w3.org/2000/svg" width="512" height="512" viewBox="0 0 512 512">
  <title>Parabolic</title>
  <desc>A barbecue grill in the main color on a skewer.</desc>
  <defs>
    <linearGradient id="main" x1="0" y1="0" x2="1" y2="1">
      <stop stop-color="{{ icon_main }}"/>
      <stop offset="1" stop-color="{{ icon_main_end }}"/>
    </linearGradient>
  </defs>
  <path d="M256 72V430" fill="none" stroke="{{ icon_shadow }}" stroke-width="26" stroke-linecap="round" stroke-linejoin="round" transform="translate(0 8)"/>
  <path d="M256 72V430" fill="none" stroke="{{ icon_ink }}" stroke-width="26" stroke-linecap="round" stroke-linejoin="round"/>
  <path d="M58 134H454V246Q454 372 328 372H184Q58 372 58 246Z" fill-rule="evenodd" fill="{{ icon_shadow }}" stroke="{{ icon_shadow }}" stroke-width="14" stroke-linejoin="round" transform="translate(0 10)"/>
  <path d="M58 134H454V246Q454 372 328 372H184Q58 372 58 246Z" fill-rule="evenodd" fill="url(#main)" stroke="url(#main)" stroke-width="14" stroke-linejoin="round"/>
  <path d="M88 166H124V286L88 240ZM150 166H186V340H150ZM212 166H236V340H212ZM276 166H300V340H276ZM326 166H362V340H326ZM388 166H424V240L388 286Z" fill-rule="evenodd" fill="{{ icon_contrast }}"/>
  <path d="M58 250H454" fill="none" stroke="{{ icon_paper }}" stroke-width="14" stroke-linecap="round" stroke-linejoin="round" opacity=".5"/>
  <circle cx="256" cy="84" r="28" fill="{{ icon_shadow }}" transform="translate(0 8)"/>
  <circle cx="256" cy="84" r="28" fill="{{ icon_paper }}"/>
  <circle cx="256" cy="84" r="9" fill="{{ icon_contrast }}"/>
</svg>
