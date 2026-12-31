<svg xmlns="http://www.w3.org/2000/svg" width="512" height="512" viewBox="0 0 512 512">
  <title>Eden</title>
  <desc>A palm tree in front of a setting sun in the main color.</desc>
  <defs>
    <linearGradient id="main" x1="0" y1="0" x2="1" y2="1">
      <stop stop-color="{{ icon_main }}"/>
      <stop offset="1" stop-color="{{ icon_main_end }}"/>
    </linearGradient>
  </defs>
  <circle cx="256" cy="250" r="194" fill="{{ icon_shadow }}" transform="translate(0 10)"/>
  <circle cx="256" cy="250" r="194" fill="{{ icon_body }}" stroke="{{ icon_edge }}" stroke-width="3"/>
  <path d="M62 226A194 194 0 0 1 450 226Z" fill-rule="evenodd" fill="{{ icon_mark }}"/>
  <path d="M62 250H450Q450 262 448 276H64Q62 262 62 250ZM68 296H444L436 324H76ZM86 344H426L408 372H104ZM122 392H390Q366 414 340 426H172Q146 414 122 392Z" fill-rule="evenodd" fill="url(#main)"/>
  <path d="M94 144A194 194 0 0 1 418 144Z" fill-rule="evenodd" fill="{{ icon_orange }}" opacity=".6"/>
  <path d="M246 178C268 252 276 344 268 446H220C240 350 240 260 226 182Z" fill-rule="evenodd" fill="{{ icon_on_main }}"/>
  <path d="M240 184C200 130 130 122 86 176C136 164 176 172 212 192C160 192 120 228 118 290C150 244 190 222 238 206C290 214 336 238 360 290C368 232 330 196 280 190C320 172 364 172 410 196C378 134 312 120 262 166C274 120 312 92 358 88C300 62 252 92 244 146C232 104 190 78 142 92C190 104 222 136 240 184Z" fill-rule="evenodd" fill="{{ icon_on_main }}"/>
</svg>
