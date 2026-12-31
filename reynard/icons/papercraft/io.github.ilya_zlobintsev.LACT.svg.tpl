<svg xmlns="http://www.w3.org/2000/svg" width="512" height="512" viewBox="0 0 512 512">
  <title>LACT</title>
  <desc>A graphics card with two fans in the main color and gold contacts.</desc>
  <defs>
    <linearGradient id="main" x1="0" y1="0" x2="1" y2="1">
      <stop stop-color="{{ icon_main }}"/>
      <stop offset="1" stop-color="{{ icon_main_end }}"/>
    </linearGradient>
  </defs>
  <path d="M54 132H90V404H72V170H54Z" fill-rule="evenodd" fill="{{ icon_shadow }}" transform="translate(0 6)"/>
  <path d="M54 132H90V404H72V170H54Z" fill-rule="evenodd" fill="{{ icon_ink }}"/>
  <rect x="150" y="330" width="180" height="46" rx="4" fill="{{ icon_shadow }}" transform="translate(0 8)"/>
  <rect x="150" y="330" width="180" height="46" rx="4" fill="{{ icon_mark }}"/>
  <rect x="86" y="150" width="372" height="200" rx="22" fill="{{ icon_shadow }}" transform="translate(0 10)"/>
  <rect x="86" y="150" width="372" height="200" rx="22" fill="{{ icon_body }}" stroke="{{ icon_edge }}" stroke-width="3"/>
  <circle cx="180" cy="250" r="78" fill="url(#main)"/>
  <circle cx="360" cy="250" r="78" fill="url(#main)"/>
  <path d="M180 250C176 210 196 184 222 186C230 214 212 240 180 250C212 274 212 306 188 322C162 312 158 280 180 250C142 262 116 244 112 220C134 202 164 216 180 250Z" fill-rule="evenodd" fill="{{ icon_shadow }}" opacity=".45"/>
  <path d="M360 250C356 210 376 184 402 186C410 214 392 240 360 250C392 274 392 306 368 322C342 312 338 280 360 250C322 262 296 244 292 220C314 202 344 216 360 250Z" fill-rule="evenodd" fill="{{ icon_shadow }}" opacity=".45"/>
  <circle cx="180" cy="250" r="18" fill="{{ icon_paper }}"/>
  <circle cx="360" cy="250" r="18" fill="{{ icon_paper }}"/>
</svg>
