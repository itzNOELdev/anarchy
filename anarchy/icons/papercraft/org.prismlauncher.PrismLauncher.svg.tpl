<svg xmlns="http://www.w3.org/2000/svg" width="512" height="512" viewBox="0 0 512 512">
  <title>Prism Launcher</title>
  <desc>A prism seen from the front, its sides in the theme's colors around a paper middle.</desc>
  <defs>
    <linearGradient id="main" x1="0" y1="0" x2="1" y2="1">
      <stop stop-color="{{ icon_main }}"/>
      <stop offset="1" stop-color="{{ icon_main_end }}"/>
    </linearGradient>
  </defs>
  <path d="M256 250V48L431 149Z" fill-rule="evenodd" fill="{{ icon_shadow }}" transform="translate(0 10)"/>
  <path d="M256 250V48L431 149Z" fill-rule="evenodd" fill="url(#main)"/>
  <path d="M256 250L431 149V351Z" fill-rule="evenodd" fill="{{ icon_shadow }}" transform="translate(0 10)"/>
  <path d="M256 250L431 149V351Z" fill-rule="evenodd" fill="{{ icon_mark }}"/>
  <path d="M256 250L431 351L256 452Z" fill-rule="evenodd" fill="{{ icon_shadow }}" transform="translate(0 10)"/>
  <path d="M256 250L431 351L256 452Z" fill-rule="evenodd" fill="{{ icon_orange }}"/>
  <path d="M256 250L256 452L81 351Z" fill-rule="evenodd" fill="{{ icon_shadow }}" transform="translate(0 10)"/>
  <path d="M256 250L256 452L81 351Z" fill-rule="evenodd" fill="{{ icon_red }}"/>
  <path d="M256 250L81 351V149Z" fill-rule="evenodd" fill="{{ icon_shadow }}" transform="translate(0 10)"/>
  <path d="M256 250L81 351V149Z" fill-rule="evenodd" fill="{{ icon_ink }}"/>
  <path d="M256 250L81 149L256 48Z" fill-rule="evenodd" fill="{{ icon_shadow }}" transform="translate(0 10)"/>
  <path d="M256 250L81 149L256 48Z" fill-rule="evenodd" fill="{{ icon_main_end }}"/>
  <path d="M256 152L340.9 201L340.9 299L256 348L171.1 299L171.1 201Z" fill="{{ icon_shadow }}" transform="translate(0 8)"/>
  <path d="M256 152L340.9 201L340.9 299L256 348L171.1 299L171.1 201Z" fill="{{ icon_paper }}"/>
  <path d="M256 250L171 201V299L256 348Z" fill-rule="evenodd" fill="{{ icon_ink }}" opacity=".35"/>
  <path d="M256 250L341 201V299L256 348Z" fill-rule="evenodd" fill="{{ icon_ink }}" opacity=".18"/>
</svg>
