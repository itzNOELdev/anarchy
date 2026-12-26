<svg xmlns="http://www.w3.org/2000/svg" width="512" height="512" viewBox="0 0 512 512">
  <title>ZapZap</title>
  <desc>A speech bubble in paper with ZapZap's Z cut from a disc in the main color.</desc>
  <defs>
    <linearGradient id="main" x1="0" y1="0" x2="1" y2="1">
      <stop stop-color="{{ icon_main }}"/>
      <stop offset="1" stop-color="{{ icon_main_end }}"/>
    </linearGradient>
  </defs>
  <path d="M256 54A194 194 0 1 1 164 420L76 440L98 356A194 194 0 0 1 256 54Z" fill-rule="evenodd" fill="{{ icon_shadow }}" transform="translate(0 10)"/>
  <path d="M256 54A194 194 0 1 1 164 420L76 440L98 356A194 194 0 0 1 256 54Z" fill-rule="evenodd" fill="{{ icon_paper }}"/>
  <circle cx="260" cy="248" r="148" fill="url(#main)"/>
  <path d="M176 168H350L268 236H400V262L330 330H168L262 262H112V236Z" fill-rule="evenodd" fill="{{ icon_paper }}"/>
</svg>
