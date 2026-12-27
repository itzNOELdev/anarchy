<svg xmlns="http://www.w3.org/2000/svg" width="512" height="512" viewBox="0 0 512 512">
  <title>ZapZap</title>
  <desc>A speech bubble in paper with ZapZap's Z on a disc in the main color.</desc>
  <defs>
    <linearGradient id="main" x1="0" y1="0" x2="1" y2="1">
      <stop stop-color="{{ icon_main }}"/>
      <stop offset="1" stop-color="{{ icon_main_end }}"/>
    </linearGradient>
  </defs>
  <path d="M256 54A194 194 0 1 1 164 420L76 440L98 356A194 194 0 0 1 256 54Z" fill-rule="evenodd" fill="{{ icon_shadow }}" transform="translate(0 10)"/>
  <path d="M256 54A194 194 0 1 1 164 420L76 440L98 356A194 194 0 0 1 256 54Z" fill-rule="evenodd" fill="{{ icon_paper }}"/>
  <circle cx="258" cy="248" r="150" fill="url(#main)"/>
  <path d="M184 164H338V210L252 288H338V332H178V288L264 208H184Z" fill-rule="evenodd" fill="{{ icon_on_main }}" stroke="{{ icon_on_main }}" stroke-width="10" stroke-linejoin="round"/>
</svg>
