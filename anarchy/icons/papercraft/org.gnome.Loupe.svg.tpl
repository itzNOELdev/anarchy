<svg xmlns="http://www.w3.org/2000/svg" width="512" height="512" viewBox="0 0 512 512">
  <title>Image Viewer</title>
  <desc>A photo of hills in the main color under a magnifying glass, on another sheet.</desc>
  <defs>
    <linearGradient id="main" x1="0" y1="0" x2="1" y2="1">
      <stop stop-color="{{ icon_main }}"/>
      <stop offset="1" stop-color="{{ icon_main_end }}"/>
    </linearGradient>
  </defs>
  <rect x="118" y="66" width="316" height="336" rx="22" fill="{{ icon_shadow }}" transform="translate(0 8) rotate(9 276 234)"/>
  <rect x="118" y="66" width="316" height="336" rx="22" fill="{{ icon_ink }}" transform="rotate(9 276 234)"/>
  <rect x="78" y="62" width="324" height="340" rx="22" fill="{{ icon_shadow }}" transform="translate(0 10)"/>
  <rect x="78" y="62" width="324" height="340" rx="22" fill="{{ icon_paper }}"/>
  <rect x="106" y="90" width="268" height="244" rx="10" fill="url(#main)"/>
  <circle cx="316" cy="146" r="28" fill="{{ icon_orange }}"/>
  <path d="M106 334V280L186 196L262 280L298 244L374 316V334Z" fill-rule="evenodd" fill="{{ icon_paper }}" opacity=".75"/>
  <path d="M318 372L404 452" fill="none" stroke="{{ icon_shadow }}" stroke-width="40" stroke-linecap="round" stroke-linejoin="round" transform="translate(0 8)"/>
  <path d="M318 372L404 452" fill="none" stroke="{{ icon_mark }}" stroke-width="40" stroke-linecap="round" stroke-linejoin="round"/>
  <circle cx="264" cy="316" r="78" fill="none" stroke="{{ icon_shadow }}" stroke-width="24" stroke-linecap="round" stroke-linejoin="round" transform="translate(0 8)"/>
  <circle cx="264" cy="316" r="78" fill="none" stroke="{{ icon_mark }}" stroke-width="24" stroke-linecap="round" stroke-linejoin="round"/>
  <circle cx="264" cy="316" r="66" fill="{{ icon_paper }}" opacity=".35"/>
</svg>
