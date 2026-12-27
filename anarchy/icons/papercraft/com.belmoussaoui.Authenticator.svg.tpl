<svg xmlns="http://www.w3.org/2000/svg" width="512" height="512" viewBox="0 0 512 512">
  <title>Authenticator</title>
  <desc>A padlock in the main color with a combination dial.</desc>
  <defs>
    <linearGradient id="main" x1="0" y1="0" x2="1" y2="1">
      <stop stop-color="{{ icon_main }}"/>
      <stop offset="1" stop-color="{{ icon_main_end }}"/>
    </linearGradient>
  </defs>
  <path d="M166 246V158A90 90 0 0 1 346 158V246" fill="none" stroke="{{ icon_shadow }}" stroke-width="40" stroke-linecap="round" stroke-linejoin="round" transform="translate(0 8)"/>
  <path d="M166 246V158A90 90 0 0 1 346 158V246" fill="none" stroke="{{ icon_ink }}" stroke-width="40" stroke-linecap="round" stroke-linejoin="round"/>
  <circle cx="256" cy="300" r="148" fill="{{ icon_shadow }}" transform="translate(0 10)"/>
  <circle cx="256" cy="300" r="148" fill="url(#main)"/>
  <circle cx="256" cy="300" r="104" fill="{{ icon_body }}" stroke="{{ icon_edge }}" stroke-width="3"/>
  <path d="M256 206V226M256 374V394M162 300H182M330 300H350M190 234L203 247M309 353L322 366M322 234L309 247M203 353L190 366" fill="none" stroke="{{ icon_ink }}" stroke-width="9" stroke-linecap="round" stroke-linejoin="round"/>
  <circle cx="256" cy="300" r="54" fill="{{ icon_shadow }}" transform="translate(0 7)"/>
  <circle cx="256" cy="300" r="54" fill="{{ icon_paper }}"/>
  <path d="M256 300V258" fill="none" stroke="{{ icon_mark }}" stroke-width="12" stroke-linecap="round" stroke-linejoin="round"/>
</svg>
