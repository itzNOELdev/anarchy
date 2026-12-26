<svg xmlns="http://www.w3.org/2000/svg" width="512" height="512" viewBox="0 0 512 512">
  <title>LosslessCut</title>
  <desc>A clapperboard in paper, open, on a disc in the main color.</desc>
  <defs>
    <linearGradient id="main" x1="0" y1="0" x2="1" y2="1">
      <stop stop-color="{{ icon_main }}"/>
      <stop offset="1" stop-color="{{ icon_main_end }}"/>
    </linearGradient>
  </defs>
  <circle cx="256" cy="250" r="194" fill="{{ icon_shadow }}" transform="translate(0 10)"/>
  <circle cx="256" cy="250" r="194" fill="url(#main)"/>
  <rect x="128" y="228" width="256" height="140" rx="14" fill="{{ icon_shadow }}" transform="translate(0 9)"/>
  <rect x="128" y="228" width="256" height="140" rx="14" fill="{{ icon_body }}" stroke="{{ icon_edge }}" stroke-width="3"/>
  <path d="M114 176L362 112L372 152L124 216Z" fill-rule="evenodd" fill="{{ icon_shadow }}" transform="translate(0 7)"/>
  <path d="M114 176L362 112L372 152L124 216Z" fill-rule="evenodd" fill="{{ icon_paper }}"/>
  <path d="M150 167L186 158L172 204L136 213ZM220 149L256 140L242 186L206 195ZM290 131L326 122L312 168L276 177Z" fill-rule="evenodd" fill="{{ icon_contrast }}"/>
  <path d="M128 228H384V262H128Z" fill-rule="evenodd" fill="{{ icon_paper }}"/>
  <path d="M160 228H194L178 262H144ZM232 228H266L250 262H216ZM304 228H338L322 262H288Z" fill-rule="evenodd" fill="{{ icon_contrast }}"/>
  <path d="M150 298H234M150 334H234M278 298H362M278 334H362" fill="none" stroke="{{ icon_mark }}" stroke-width="8" stroke-linecap="round" stroke-linejoin="round"/>
  <path d="M256 262V368" fill="none" stroke="{{ icon_orange }}" stroke-width="8" stroke-linecap="round" stroke-linejoin="round"/>
</svg>
