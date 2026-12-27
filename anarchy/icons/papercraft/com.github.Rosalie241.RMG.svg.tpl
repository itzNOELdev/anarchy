<svg xmlns="http://www.w3.org/2000/svg" width="512" height="512" viewBox="0 0 512 512">
  <title>Rosalie's Mupen GUI</title>
  <desc>A block M in the main color with a plus in the highlight.</desc>
  <defs>
    <linearGradient id="main" x1="0" y1="0" x2="1" y2="1">
      <stop stop-color="{{ icon_main }}"/>
      <stop offset="1" stop-color="{{ icon_main_end }}"/>
    </linearGradient>
  </defs>
  <g transform="translate(254 234) scale(1.02) translate(-256 -250)">
    <path d="M66 128L122 98L178 128L256 214L334 128L390 98L446 128V348L390 380L334 348V262L256 344L178 262V348L122 380L66 348Z" fill-rule="evenodd" fill="{{ icon_shadow }}" transform="translate(0 10)"/>
    <path d="M66 128L122 98L178 128L256 214L334 128L390 98L446 128V348L390 380L334 348V262L256 344L178 262V348L122 380L66 348Z" fill-rule="evenodd" fill="{{ icon_shadow }}"/>
    <path d="M66 128L122 160V380L66 348ZM178 128L122 160V262L256 400V300ZM334 128L256 214V300L334 218V348L390 380V160Z" fill-rule="evenodd" fill="url(#main)"/>
    <path d="M66 128L122 98L178 128L122 160ZM334 128L390 98L446 128L390 160Z" fill-rule="evenodd" fill="{{ icon_paper }}"/>
    <path d="M122 160L178 128L256 214V300ZM390 160L446 128V348L390 380Z" fill-rule="evenodd" fill="{{ icon_main_end }}"/>
    <path d="M122 160L178 128L256 214V300ZM390 160L446 128V348L390 380Z" fill-rule="evenodd" fill="{{ icon_shadow }}" opacity=".3"/>
    <path d="M366 316H414V360H458V408H414V452H366V408H322V360H366Z" fill-rule="evenodd" fill="{{ icon_shadow }}" transform="translate(0 8)"/>
    <path d="M366 316H414V360H458V408H414V452H366V408H322V360H366Z" fill-rule="evenodd" fill="{{ icon_mark }}"/>
  </g>
</svg>
