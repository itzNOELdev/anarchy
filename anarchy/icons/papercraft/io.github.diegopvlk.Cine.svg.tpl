<svg xmlns="http://www.w3.org/2000/svg" width="512" height="512" viewBox="0 0 512 512">
  <title>Cine</title>
  <desc>A screen with a play mark in paper under a row of film holes, in the main color.</desc>
  <defs>
    <linearGradient id="main" x1="0" y1="0" x2="1" y2="1">
      <stop stop-color="{{ icon_main }}"/>
      <stop offset="1" stop-color="{{ icon_main_end }}"/>
    </linearGradient>
  </defs>
  <rect x="62" y="58" width="388" height="388" rx="44" fill="{{ icon_shadow }}" transform="translate(0 10)"/>
  <rect x="62" y="58" width="388" height="388" rx="44" fill="url(#main)"/>
  <path d="M92 84H132V118H92ZM164 84H204V118H164ZM236 84H276V118H236ZM308 84H348V118H308ZM380 84H420V118H380Z" fill-rule="evenodd" fill="{{ icon_paper }}"/>
  <rect x="90" y="146" width="332" height="262" rx="20" fill="{{ icon_contrast }}"/>
  <path d="M210.4 217L319 276L210.4 335Z" fill="{{ icon_paper }}" stroke="{{ icon_paper }}" stroke-width="16" stroke-linejoin="round"/>
  <rect x="118" y="376" width="130" height="12" rx="6" fill="{{ icon_mark }}"/>
  <rect x="248" y="376" width="146" height="12" rx="6" fill="{{ icon_ink }}"/>
</svg>
