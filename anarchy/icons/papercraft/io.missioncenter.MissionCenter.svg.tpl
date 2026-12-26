<svg xmlns="http://www.w3.org/2000/svg" width="512" height="512" viewBox="0 0 512 512">
  <title>Mission Center</title>
  <desc>A monitor split in two, showing a pulse in the main color and lists of readings.</desc>
  <defs>
    <linearGradient id="main" x1="0" y1="0" x2="1" y2="1">
      <stop stop-color="{{ icon_main }}"/>
      <stop offset="1" stop-color="{{ icon_main_end }}"/>
    </linearGradient>
  </defs>
  <path d="M206 372H306L322 430H190Z" fill-rule="evenodd" fill="{{ icon_shadow }}" transform="translate(0 6)"/>
  <path d="M206 372H306L322 430H190Z" fill-rule="evenodd" fill="{{ icon_ink }}"/>
  <rect x="52" y="84" width="408" height="300" rx="28" fill="{{ icon_shadow }}" transform="translate(0 10)"/>
  <rect x="52" y="84" width="408" height="300" rx="28" fill="{{ icon_body }}" stroke="{{ icon_edge }}" stroke-width="3"/>
  <rect x="78" y="110" width="124" height="248" rx="14" fill="{{ icon_paper }}"/>
  <rect x="220" y="110" width="214" height="248" rx="14" fill="{{ icon_contrast }}"/>
  <path d="M236 246H280L302 184L336 306L360 246H418" fill="none" stroke="url(#main)" stroke-width="16" stroke-linecap="round" stroke-linejoin="round"/>
  <path d="M94 154H118L128 134L144 172L154 154H186" fill="none" stroke="{{ icon_mark }}" stroke-width="10" stroke-linecap="round" stroke-linejoin="round"/>
  <path d="M94 214H118L128 194L144 232L154 214H186" fill="none" stroke="url(#main)" stroke-width="10" stroke-linecap="round" stroke-linejoin="round"/>
  <path d="M94 274H118L128 254L144 292L154 274H186" fill="none" stroke="{{ icon_mark }}" stroke-width="10" stroke-linecap="round" stroke-linejoin="round"/>
  <rect x="96" y="316" width="88" height="14" rx="7" fill="{{ icon_ink }}"/>
</svg>
