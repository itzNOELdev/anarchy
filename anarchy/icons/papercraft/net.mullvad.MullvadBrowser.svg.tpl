<svg xmlns="http://www.w3.org/2000/svg" width="512" height="512" viewBox="0 0 512 512">
  <title>Mullvad Browser</title>
  <desc>A heavy M in paper on a tile in the main color.</desc>
  <defs>
    <linearGradient id="main" x1="0" y1="0" x2="1" y2="1">
      <stop stop-color="{{ icon_main }}"/>
      <stop offset="1" stop-color="{{ icon_main_end }}"/>
    </linearGradient>
  </defs>
  <rect x="62" y="58" width="388" height="388" rx="88" fill="{{ icon_shadow }}" transform="translate(0 10)"/>
  <rect x="62" y="58" width="388" height="388" rx="88" fill="url(#main)"/>
  <path d="M112 128H184L256 236L328 128H400V376H324V244L256 344L188 244V376H112Z" fill-rule="evenodd" fill="{{ icon_shadow }}" transform="translate(0 9)"/>
  <path d="M112 128H184L256 236L328 128H400V376H324V244L256 344L188 244V376H112Z" fill-rule="evenodd" fill="{{ icon_paper }}"/>
  <path d="M184 128L256 236L328 128H400L256 344L112 128Z" fill-rule="evenodd" fill="{{ icon_mark }}"/>
</svg>
