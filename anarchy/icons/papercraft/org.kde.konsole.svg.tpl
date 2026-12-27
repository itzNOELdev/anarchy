<svg xmlns="http://www.w3.org/2000/svg" width="512" height="512" viewBox="0 0 512 512">
  <title>Konsole</title>
  <desc>A dark terminal with a prompt in paper and a corner in the main color.</desc>
  <defs>
    <linearGradient id="main" x1="0" y1="0" x2="1" y2="1">
      <stop stop-color="{{ icon_main }}"/>
      <stop offset="1" stop-color="{{ icon_main_end }}"/>
    </linearGradient>
  </defs>
  <rect x="62" y="62" width="388" height="382" rx="28" fill="{{ icon_shadow }}" transform="translate(0 10)"/>
  <rect x="62" y="62" width="388" height="382" rx="28" fill="{{ icon_body }}" stroke="{{ icon_edge }}" stroke-width="3"/>
  <path d="M450 268V416A28 28 0 0 1 422 444H274Z" fill-rule="evenodd" fill="{{ icon_mark }}"/>
  <path d="M190 162L282 252L190 342" fill="none" stroke="{{ icon_shadow }}" stroke-width="38" stroke-linecap="round" stroke-linejoin="round" transform="translate(0 8)"/>
  <path d="M190 162L282 252L190 342" fill="none" stroke="url(#main)" stroke-width="38" stroke-linecap="round" stroke-linejoin="round"/>
</svg>
