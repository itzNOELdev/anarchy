<svg xmlns="http://www.w3.org/2000/svg" width="512" height="512" viewBox="0 0 512 512">
  <title>Maps</title>
  <desc>A folded map in paper and the main color with a pin in the highlight.</desc>
  <defs>
    <linearGradient id="main" x1="0" y1="0" x2="1" y2="1">
      <stop stop-color="{{ icon_main }}"/>
      <stop offset="1" stop-color="{{ icon_main_end }}"/>
    </linearGradient>
  </defs>
  <path d="M60 156L176 112V398L60 442Z" fill-rule="evenodd" fill="{{ icon_shadow }}" transform="translate(0 10)"/>
  <path d="M60 156L176 112V398L60 442Z" fill-rule="evenodd" fill="{{ icon_paper }}"/>
  <path d="M176 112L300 156V442L176 398Z" fill-rule="evenodd" fill="{{ icon_shadow }}" transform="translate(0 10)"/>
  <path d="M176 112L300 156V442L176 398Z" fill-rule="evenodd" fill="url(#main)"/>
  <path d="M300 156L452 112V398L300 442Z" fill-rule="evenodd" fill="{{ icon_shadow }}" transform="translate(0 10)"/>
  <path d="M300 156L452 112V398L300 442Z" fill-rule="evenodd" fill="{{ icon_paper }}"/>
  <path d="M60 326C110 280 140 330 176 290" fill="none" stroke="{{ icon_ink }}" stroke-width="14" stroke-linecap="round" stroke-linejoin="round" opacity=".55"/>
  <path d="M176 290C214 250 250 310 300 262" fill="none" stroke="{{ icon_paper }}" stroke-width="16" stroke-linecap="round" stroke-linejoin="round" opacity=".7"/>
  <path d="M300 262C350 216 400 330 452 290" fill="none" stroke="{{ icon_ink }}" stroke-width="14" stroke-linecap="round" stroke-linejoin="round" opacity=".55"/>
  <path d="M300 156L322 150V436L300 442Z" fill-rule="evenodd" fill="{{ icon_ink }}" opacity=".35"/>
  <path d="M176 112L198 120V406L176 398Z" fill-rule="evenodd" fill="{{ icon_shadow }}" opacity=".25"/>
  <path d="M346 48A84 84 0 0 1 430 132C430 194 372 226 346 286C320 226 262 194 262 132A84 84 0 0 1 346 48Z" fill-rule="evenodd" fill="{{ icon_shadow }}" transform="translate(0 9)"/>
  <path d="M346 48A84 84 0 0 1 430 132C430 194 372 226 346 286C320 226 262 194 262 132A84 84 0 0 1 346 48Z" fill-rule="evenodd" fill="{{ icon_mark }}"/>
  <circle cx="346" cy="132" r="32" fill="{{ icon_paper }}"/>
</svg>
