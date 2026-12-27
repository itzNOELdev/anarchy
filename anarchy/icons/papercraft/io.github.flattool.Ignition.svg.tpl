<svg xmlns="http://www.w3.org/2000/svg" width="512" height="512" viewBox="0 0 512 512">
  <title>Ignition</title>
  <desc>A launch button in the main color with a rocket on it, on a plate with warning stripes.</desc>
  <defs>
    <linearGradient id="main" x1="0" y1="0" x2="1" y2="1">
      <stop stop-color="{{ icon_main }}"/>
      <stop offset="1" stop-color="{{ icon_main_end }}"/>
    </linearGradient>
  </defs>
  <rect x="62" y="56" width="388" height="388" rx="28" fill="{{ icon_shadow }}" transform="translate(0 10)"/>
  <rect x="62" y="56" width="388" height="388" rx="28" fill="{{ icon_body }}" stroke="{{ icon_edge }}" stroke-width="3"/>
  <path d="M88 82H172L88 166ZM424 82V166L340 82ZM88 418V334L172 418ZM424 418H340L424 334Z" fill-rule="evenodd" fill="{{ icon_mark }}"/>
  <circle cx="256" cy="250" r="138" fill="{{ icon_shadow }}" transform="translate(0 9)"/>
  <circle cx="256" cy="250" r="138" fill="url(#main)"/>
  <path d="M334 172C290 168 252 184 230 218L194 222L170 254L208 260L246 298L252 336L284 312L288 276C322 254 338 216 334 172ZM196 288C172 294 166 318 164 342C188 340 212 334 218 310Z" fill-rule="evenodd" fill="{{ icon_on_main }}"/>
</svg>
