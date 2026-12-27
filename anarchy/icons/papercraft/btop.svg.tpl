<svg xmlns="http://www.w3.org/2000/svg" width="512" height="512" viewBox="0 0 512 512">
  <title>Activity Monitor</title>
  <desc>A dark window with a load graph in the main color and two meters below it.</desc>
  <defs>
    <linearGradient id="main" x1="0" y1="0" x2="1" y2="1">
      <stop stop-color="{{ icon_main }}"/>
      <stop offset="1" stop-color="{{ icon_main_end }}"/>
    </linearGradient>
  </defs>
  <rect x="44" y="58" width="424" height="388" rx="34" fill="{{ icon_shadow }}" transform="translate(0 10)"/>
  <rect x="44" y="58" width="424" height="388" rx="34" fill="{{ icon_body }}" stroke="{{ icon_edge }}" stroke-width="3"/>
  <rect x="78" y="90" width="92" height="20" rx="10" fill="{{ icon_mark }}"/>
  <rect x="190" y="90" width="60" height="20" rx="10" fill="{{ icon_ink }}" opacity=".6"/>
  <path d="M78 300V236H122V190H166V148H210V212H254V176H298V132H342V196H386V160H434V300Z" fill-rule="evenodd" fill="{{ icon_shadow }}" transform="translate(0 8)"/>
  <path d="M78 300V236H122V190H166V148H210V212H254V176H298V132H342V196H386V160H434V300Z" fill-rule="evenodd" fill="url(#main)"/>
  <rect x="78" y="338" width="356" height="24" rx="12" fill="{{ icon_shadow }}"/>
  <rect x="78" y="338" width="248" height="24" rx="12" fill="url(#main)"/>
  <rect x="78" y="386" width="356" height="24" rx="12" fill="{{ icon_shadow }}"/>
  <rect x="78" y="386" width="148" height="24" rx="12" fill="{{ icon_mark }}"/>
</svg>
