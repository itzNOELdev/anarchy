<svg xmlns="http://www.w3.org/2000/svg" width="512" height="512" viewBox="0 0 512 512">
  <title>GOverlay</title>
  <desc>Three frames laid over one another, in the highlight, the main color and paper.</desc>
  <defs>
    <linearGradient id="main" x1="0" y1="0" x2="1" y2="1">
      <stop stop-color="{{ icon_main }}"/>
      <stop offset="1" stop-color="{{ icon_main_end }}"/>
    </linearGradient>
  </defs>
  <path d="M440 206V406Q440 430 416 430H214" fill="none" stroke="{{ icon_shadow }}" stroke-width="20" stroke-linecap="round" stroke-linejoin="round" transform="translate(0 7)"/>
  <path d="M440 206V406Q440 430 416 430H214" fill="none" stroke="{{ icon_mark }}" stroke-width="20" stroke-linecap="round" stroke-linejoin="round"/>
  <path d="M400 166V366Q400 390 376 390H174" fill="none" stroke="{{ icon_shadow }}" stroke-width="20" stroke-linecap="round" stroke-linejoin="round" transform="translate(0 7)"/>
  <path d="M400 166V366Q400 390 376 390H174" fill="none" stroke="url(#main)" stroke-width="20" stroke-linecap="round" stroke-linejoin="round"/>
  <rect x="60" y="60" width="300" height="290" rx="22" fill="{{ icon_shadow }}" transform="translate(0 10)"/>
  <rect x="60" y="60" width="300" height="290" rx="22" fill="{{ icon_paper }}"/>
  <rect x="82" y="82" width="256" height="246" rx="16" fill="{{ icon_body }}" stroke="{{ icon_edge }}" stroke-width="3"/>
  <path d="M112 292L172 212L214 256L266 178L308 236V292Z" fill-rule="evenodd" fill="url(#main)"/>
  <circle cx="142" cy="138" r="20" fill="{{ icon_mark }}"/>
</svg>
