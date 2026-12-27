<svg xmlns="http://www.w3.org/2000/svg" width="512" height="512" viewBox="0 0 512 512">
  <title>Contacts</title>
  <desc>An address book in the main color with an at sign in paper and three tabs.</desc>
  <defs>
    <linearGradient id="main" x1="0" y1="0" x2="1" y2="1">
      <stop stop-color="{{ icon_main }}"/>
      <stop offset="1" stop-color="{{ icon_main_end }}"/>
    </linearGradient>
  </defs>
  <rect x="390" y="98" width="54" height="84" rx="12" fill="{{ icon_shadow }}" transform="translate(0 8)"/>
  <rect x="390" y="98" width="54" height="84" rx="12" fill="{{ icon_mark }}"/>
  <rect x="390" y="204" width="54" height="84" rx="12" fill="{{ icon_shadow }}" transform="translate(0 8)"/>
  <rect x="390" y="204" width="54" height="84" rx="12" fill="{{ icon_orange }}"/>
  <rect x="390" y="310" width="54" height="84" rx="12" fill="{{ icon_shadow }}" transform="translate(0 8)"/>
  <rect x="390" y="310" width="54" height="84" rx="12" fill="{{ icon_paper }}"/>
  <rect x="72" y="58" width="344" height="388" rx="28" fill="{{ icon_shadow }}" transform="translate(0 10)"/>
  <rect x="72" y="58" width="344" height="388" rx="28" fill="url(#main)"/>
  <rect x="72" y="58" width="50" height="388" rx="25" fill="{{ icon_shadow }}" opacity=".3"/>
  <circle cx="270" cy="244" r="34" fill="none" stroke="{{ icon_on_main }}" stroke-width="22" stroke-linecap="round" stroke-linejoin="round"/>
  <path d="M304 210V256Q304 290 334 290Q364 290 364 244A94 94 0 1 0 326 320" fill="none" stroke="{{ icon_on_main }}" stroke-width="22" stroke-linecap="round" stroke-linejoin="round"/>
</svg>
