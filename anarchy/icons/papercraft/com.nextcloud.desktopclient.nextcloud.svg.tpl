<svg xmlns="http://www.w3.org/2000/svg" width="512" height="512" viewBox="0 0 512 512">
  <title>Nextcloud</title>
  <desc>Nextcloud's three rings in paper on a disc in the main color.</desc>
  <defs>
    <linearGradient id="main" x1="0" y1="0" x2="1" y2="1">
      <stop stop-color="{{ icon_main }}"/>
      <stop offset="1" stop-color="{{ icon_main_end }}"/>
    </linearGradient>
  </defs>
  <circle cx="256" cy="250" r="194" fill="{{ icon_shadow }}" transform="translate(0 10)"/>
  <circle cx="256" cy="250" r="194" fill="url(#main)"/>
  <circle cx="256" cy="250" r="58" fill="none" stroke="{{ icon_shadow }}" stroke-width="28" stroke-linecap="round" stroke-linejoin="round" transform="translate(0 7)"/>
  <circle cx="256" cy="250" r="58" fill="none" stroke="{{ icon_paper }}" stroke-width="28" stroke-linecap="round" stroke-linejoin="round"/>
  <circle cx="140" cy="250" r="36" fill="none" stroke="{{ icon_shadow }}" stroke-width="26" stroke-linecap="round" stroke-linejoin="round" transform="translate(0 7)"/>
  <circle cx="140" cy="250" r="36" fill="none" stroke="{{ icon_paper }}" stroke-width="26" stroke-linecap="round" stroke-linejoin="round"/>
  <circle cx="372" cy="250" r="36" fill="none" stroke="{{ icon_shadow }}" stroke-width="26" stroke-linecap="round" stroke-linejoin="round" transform="translate(0 7)"/>
  <circle cx="372" cy="250" r="36" fill="none" stroke="{{ icon_paper }}" stroke-width="26" stroke-linecap="round" stroke-linejoin="round"/>
</svg>
