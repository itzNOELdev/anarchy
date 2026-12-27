<svg xmlns="http://www.w3.org/2000/svg" width="512" height="512" viewBox="0 0 512 512">
  <title>Virtual Machine Manager</title>
  <desc>A window listing virtual machines, each with its screen.</desc>
  <defs>
    <linearGradient id="main" x1="0" y1="0" x2="1" y2="1">
      <stop stop-color="{{ icon_main }}"/>
      <stop offset="1" stop-color="{{ icon_main_end }}"/>
    </linearGradient>
  </defs>
  <rect x="58" y="66" width="396" height="368" rx="28" fill="{{ icon_shadow }}" transform="translate(0 10)"/>
  <rect x="58" y="66" width="396" height="368" rx="28" fill="{{ icon_body }}" stroke="{{ icon_edge }}" stroke-width="3"/>
  <path d="M58 94Q58 66 86 66H426Q454 66 454 94V144H58Z" fill-rule="evenodd" fill="url(#main)"/>
  <circle cx="96" cy="105" r="11" fill="{{ icon_on_main }}"/>
  <circle cx="132" cy="105" r="11" fill="{{ icon_on_main }}"/>
  <rect x="90" y="176" width="332" height="104" rx="16" fill="{{ icon_shadow }}" transform="translate(0 7)"/>
  <rect x="90" y="176" width="332" height="104" rx="16" fill="{{ icon_paper }}"/>
  <rect x="90" y="300" width="332" height="104" rx="16" fill="{{ icon_shadow }}" transform="translate(0 7)"/>
  <rect x="90" y="300" width="332" height="104" rx="16" fill="{{ icon_paper }}"/>
  <rect x="112" y="198" width="88" height="60" rx="10" fill="url(#main)"/>
  <rect x="112" y="322" width="88" height="60" rx="10" fill="{{ icon_mark }}"/>
  <path d="M228 228H384M228 352H336" fill="none" stroke="{{ icon_ink }}" stroke-width="18" stroke-linecap="round" stroke-linejoin="round"/>
</svg>
