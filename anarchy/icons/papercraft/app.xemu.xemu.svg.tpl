<svg xmlns="http://www.w3.org/2000/svg" width="512" height="512" viewBox="0 0 512 512">
  <title>xemu</title>
  <desc>An X of two crossed bars on a dark disc ringed in the main color.</desc>
  <defs>
    <linearGradient id="main" x1="0" y1="0" x2="1" y2="1">
      <stop stop-color="{{ icon_main }}"/>
      <stop offset="1" stop-color="{{ icon_main_end }}"/>
    </linearGradient>
  </defs>
  <circle cx="256" cy="250" r="194" fill="{{ icon_shadow }}" transform="translate(0 10)"/>
  <circle cx="256" cy="250" r="194" fill="{{ icon_body }}" stroke="{{ icon_edge }}" stroke-width="3"/>
  <circle cx="256" cy="250" r="170" fill="none" stroke="url(#main)" stroke-width="14" stroke-linecap="round" stroke-linejoin="round"/>
  <path d="M306 146H372L204 354H138Z" fill-rule="evenodd" fill="{{ icon_shadow }}" transform="translate(0 8)"/>
  <path d="M306 146H372L204 354H138Z" fill-rule="evenodd" fill="{{ icon_mark }}"/>
  <path d="M138 146H204L372 354H306Z" fill-rule="evenodd" fill="{{ icon_shadow }}" transform="translate(0 8)"/>
  <path d="M138 146H204L372 354H306Z" fill-rule="evenodd" fill="url(#main)"/>
</svg>
