<svg xmlns="http://www.w3.org/2000/svg" width="512" height="512" viewBox="0 0 512 512">
  <title>darktable</title>
  <desc>A camera's shutter half open, its six blades in the theme's colors.</desc>
  <defs>
    <linearGradient id="main" x1="0" y1="0" x2="1" y2="1">
      <stop stop-color="{{ icon_main }}"/>
      <stop offset="1" stop-color="{{ icon_main_end }}"/>
    </linearGradient>
  </defs>
  <circle cx="256" cy="250" r="194" fill="{{ icon_shadow }}" transform="translate(0 10)"/>
  <circle cx="256" cy="250" r="194" fill="{{ icon_body }}" stroke="{{ icon_edge }}" stroke-width="3"/>
  <path d="M203 76A182 182 0 0 1 366 105L319 239L289 188Z" fill-rule="evenodd" fill="url(#main)"/>
  <path d="M380 117A182 182 0 0 1 437 272L297 299L326 248Z" fill-rule="evenodd" fill="{{ icon_mark }}"/>
  <path d="M433 291A182 182 0 0 1 327 418L234 310L293 309Z" fill-rule="evenodd" fill="{{ icon_orange }}"/>
  <path d="M309 424A182 182 0 0 1 146 395L193 261L223 312Z" fill-rule="evenodd" fill="{{ icon_paper }}"/>
  <path d="M132 383A182 182 0 0 1 75 228L215 201L186 252Z" fill-rule="evenodd" fill="{{ icon_red }}"/>
  <path d="M79 209A182 182 0 0 1 185 82L278 190L219 191Z" fill-rule="evenodd" fill="{{ icon_main_end }}"/>
  <circle cx="256" cy="250" r="24" fill="{{ icon_paper }}"/>
</svg>
