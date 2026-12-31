<svg xmlns="http://www.w3.org/2000/svg" width="512" height="512" viewBox="0 0 512 512">
  <title>Tor Browser</title>
  <desc>Half an onion: rings in paper on the right of a disc in the main color.</desc>
  <defs>
    <linearGradient id="main" x1="0" y1="0" x2="1" y2="1">
      <stop stop-color="{{ icon_main }}"/>
      <stop offset="1" stop-color="{{ icon_main_end }}"/>
    </linearGradient>
  </defs>
  <circle cx="256" cy="250" r="194" fill="{{ icon_shadow }}" transform="translate(0 10)"/>
  <circle cx="256" cy="250" r="194" fill="url(#main)"/>
  <path d="M256 82A168 168 0 0 1 256 418V390A140 140 0 0 0 256 110ZM256 138A112 112 0 0 1 256 362V334A84 84 0 0 0 256 166ZM256 194A56 56 0 0 1 256 306Z" fill-rule="evenodd" fill="{{ icon_on_main }}"/>
  <path d="M256 194A56 56 0 0 1 256 306Z" fill-rule="evenodd" fill="{{ icon_on_main }}"/>
</svg>
