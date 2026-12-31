<svg xmlns="http://www.w3.org/2000/svg" width="512" height="512" viewBox="0 0 512 512">
  <title>Camera</title>
  <desc>A camera's lens, ringed in paper, with its glass in the main color and the highlight.</desc>
  <defs>
    <linearGradient id="main" x1="0" y1="0" x2="1" y2="1">
      <stop stop-color="{{ icon_main }}"/>
      <stop offset="1" stop-color="{{ icon_main_end }}"/>
    </linearGradient>
  </defs>
  <circle cx="256" cy="250" r="194" fill="{{ icon_shadow }}" transform="translate(0 10)"/>
  <circle cx="256" cy="250" r="194" fill="{{ icon_paper }}"/>
  <circle cx="256" cy="250" r="160" fill="{{ icon_body }}" stroke="{{ icon_edge }}" stroke-width="3"/>
  <circle cx="256" cy="250" r="128" fill="url(#main)"/>
  <path d="M256 250L384 250A128 128 0 0 1 128 250Z" fill="{{ icon_mark_on_main }}"/>
  <circle cx="256" cy="250" r="78" fill="{{ icon_shadow }}" opacity=".55"/>
  <circle cx="212" cy="204" r="30" fill="{{ icon_paper }}"/>
  <circle cx="298" cy="294" r="14" fill="{{ icon_paper }}" opacity=".8"/>
</svg>
