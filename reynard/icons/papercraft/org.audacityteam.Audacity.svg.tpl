<svg xmlns="http://www.w3.org/2000/svg" width="512" height="512" viewBox="0 0 512 512">
  <title>Audacity</title>
  <desc>Audacity's headphones around a beat of sound, cut into a disc in the main color.</desc>
  <defs>
    <linearGradient id="main" x1="0" y1="0" x2="1" y2="1">
      <stop stop-color="{{ icon_main }}"/>
      <stop offset="1" stop-color="{{ icon_main_end }}"/>
    </linearGradient>
  </defs>
  <circle cx="256" cy="250" r="194" fill="{{ icon_shadow }}" transform="translate(0 10)"/>
  <circle cx="256" cy="250" r="194" fill="url(#main)"/>
  <path d="M166.9 248.5A90 90 0 1 1 345.1 248.5" fill="none" stroke="{{ icon_on_main }}" stroke-width="40" stroke-linecap="butt" stroke-linejoin="round"/>
  <circle cx="176" cy="312" r="50" fill="{{ icon_on_main }}"/>
  <circle cx="336" cy="312" r="50" fill="{{ icon_on_main }}"/>
  <path d="M256 244L276 312L256 380L236 312Z" fill-rule="evenodd" fill="{{ icon_on_main }}"/>
</svg>
