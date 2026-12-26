<svg xmlns="http://www.w3.org/2000/svg" width="512" height="512" viewBox="0 0 512 512">
  <title>Text Editor</title>
  <desc>A written page in paper with a header in the main color and a pencil in the highlight.</desc>
  <defs>
    <linearGradient id="main" x1="0" y1="0" x2="1" y2="1">
      <stop stop-color="{{ icon_main }}"/>
      <stop offset="1" stop-color="{{ icon_main_end }}"/>
    </linearGradient>
  </defs>
  <rect x="76" y="62" width="330" height="380" rx="28" fill="{{ icon_shadow }}" transform="translate(0 10)"/>
  <rect x="76" y="62" width="330" height="380" rx="28" fill="{{ icon_paper }}"/>
  <path d="M76 90Q76 62 104 62H378Q406 62 406 90V130H76Z" fill-rule="evenodd" fill="url(#main)"/>
  <rect x="112" y="170" width="220" height="16" rx="8" fill="{{ icon_ink }}" opacity=".6"/>
  <rect x="112" y="212" width="160" height="16" rx="8" fill="{{ icon_ink }}" opacity=".6"/>
  <rect x="112" y="254" width="120" height="16" rx="8" fill="{{ icon_ink }}" opacity=".6"/>
  <rect x="112" y="380" width="90" height="16" rx="8" fill="{{ icon_ink }}" opacity=".6"/>
  <rect x="318" y="128" width="64" height="236" rx="0" fill="{{ icon_shadow }}" transform="translate(0 9) rotate(40 350 246)"/>
  <rect x="318" y="128" width="64" height="236" rx="0" fill="{{ icon_mark }}" transform="rotate(40 350 246)"/>
  <rect x="318" y="100" width="64" height="40" rx="12" fill="{{ icon_orange }}" transform="rotate(40 350 246)"/>
  <path d="M318 364H382L350 424Z" fill-rule="evenodd" fill="{{ icon_shadow }}" transform="translate(0 6) rotate(40 350 246)"/>
  <path d="M318 364H382L350 424Z" fill-rule="evenodd" fill="{{ icon_paper }}" transform="rotate(40 350 246)"/>
  <path d="M337 400H363L350 424Z" fill-rule="evenodd" fill="{{ icon_contrast }}" transform="rotate(40 350 246)"/>
</svg>
