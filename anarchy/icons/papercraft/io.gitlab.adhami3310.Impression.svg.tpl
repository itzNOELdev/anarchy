<svg xmlns="http://www.w3.org/2000/svg" width="512" height="512" viewBox="0 0 512 512">
  <title>Impression</title>
  <desc>A disc in the main color behind a USB stick in the highlight.</desc>
  <defs>
    <linearGradient id="main" x1="0" y1="0" x2="1" y2="1">
      <stop stop-color="{{ icon_main }}"/>
      <stop offset="1" stop-color="{{ icon_main_end }}"/>
    </linearGradient>
  </defs>
  <circle cx="296" cy="250" r="160" fill="{{ icon_shadow }}" transform="translate(0 10)"/>
  <circle cx="296" cy="250" r="160" fill="url(#main)"/>
  <path d="M296 250L376 111.4A160 160 0 0 1 446.4 195.3Z" fill="{{ icon_paper }}" opacity=".4"/>
  <circle cx="296" cy="250" r="56" fill="{{ icon_paper }}"/>
  <circle cx="296" cy="250" r="24" fill="{{ icon_contrast }}"/>
  <rect x="92" y="358" width="88" height="82" rx="8" fill="{{ icon_shadow }}" transform="translate(0 8)"/>
  <rect x="92" y="358" width="88" height="82" rx="8" fill="{{ icon_ink }}"/>
  <path d="M108 394H128V416H108ZM144 394H164V416H144Z" fill-rule="evenodd" fill="{{ icon_paper }}"/>
  <rect x="68" y="64" width="136" height="304" rx="26" fill="{{ icon_shadow }}" transform="translate(0 9)"/>
  <rect x="68" y="64" width="136" height="304" rx="26" fill="{{ icon_mark }}"/>
  <path d="M136 300V136M136 262L104 230V200M136 232L168 206V178" fill="none" stroke="{{ icon_paper }}" stroke-width="12" stroke-linecap="round" stroke-linejoin="round"/>
  <path d="M136 108L154 138H118Z" fill-rule="evenodd" fill="{{ icon_paper }}"/>
  <circle cx="136" cy="306" r="16" fill="{{ icon_paper }}"/>
  <circle cx="104" cy="196" r="12" fill="{{ icon_paper }}"/>
  <rect x="157" y="164" width="22" height="22" fill="{{ icon_paper }}"/>
</svg>
