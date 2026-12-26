<svg xmlns="http://www.w3.org/2000/svg" width="512" height="512" viewBox="0 0 512 512">
  <title>Backups</title>
  <desc>A safe with its dial in the main color and a handle in the highlight.</desc>
  <defs>
    <linearGradient id="main" x1="0" y1="0" x2="1" y2="1">
      <stop stop-color="{{ icon_main }}"/>
      <stop offset="1" stop-color="{{ icon_main_end }}"/>
    </linearGradient>
  </defs>
  <path d="M110 430H170V452H110ZM342 430H402V452H342Z" fill-rule="evenodd" fill="{{ icon_ink }}"/>
  <rect x="76" y="58" width="360" height="382" rx="30" fill="{{ icon_shadow }}" transform="translate(0 10)"/>
  <rect x="76" y="58" width="360" height="382" rx="30" fill="{{ icon_body }}" stroke="{{ icon_edge }}" stroke-width="3"/>
  <rect x="104" y="86" width="304" height="326" rx="18" fill="{{ icon_shadow }}" transform="translate(0 8)"/>
  <rect x="104" y="86" width="304" height="326" rx="18" fill="{{ icon_paper }}"/>
  <rect x="62" y="128" width="34" height="58" rx="8" fill="{{ icon_shadow }}" transform="translate(0 5)"/>
  <rect x="62" y="128" width="34" height="58" rx="8" fill="{{ icon_ink }}"/>
  <rect x="62" y="312" width="34" height="58" rx="8" fill="{{ icon_shadow }}" transform="translate(0 5)"/>
  <rect x="62" y="312" width="34" height="58" rx="8" fill="{{ icon_ink }}"/>
  <circle cx="256" cy="186" r="66" fill="none" stroke="{{ icon_ink }}" stroke-width="8" stroke-linecap="round" stroke-linejoin="round" opacity=".45"/>
  <circle cx="256" cy="186" r="52" fill="{{ icon_shadow }}" transform="translate(0 7)"/>
  <circle cx="256" cy="186" r="52" fill="url(#main)"/>
  <path d="M256 186L282 160" fill="none" stroke="{{ icon_paper }}" stroke-width="12" stroke-linecap="round" stroke-linejoin="round"/>
  <circle cx="256" cy="186" r="9" fill="{{ icon_contrast }}"/>
  <path d="M256 332V282M256 332L214 358M256 332L298 358" fill="none" stroke="{{ icon_shadow }}" stroke-width="22" stroke-linecap="round" stroke-linejoin="round" transform="translate(0 7)"/>
  <path d="M256 332V282M256 332L214 358M256 332L298 358" fill="none" stroke="{{ icon_mark }}" stroke-width="22" stroke-linecap="round" stroke-linejoin="round"/>
  <circle cx="256" cy="332" r="22" fill="{{ icon_mark }}"/>
</svg>
