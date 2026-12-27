<svg xmlns="http://www.w3.org/2000/svg" width="512" height="512" viewBox="0 0 512 512">
  <title>Minecraft Bedrock Launcher</title>
  <desc>A block of stone seen from its corner, with grass in the main color.</desc>
  <defs>
    <linearGradient id="main" x1="0" y1="0" x2="1" y2="1">
      <stop stop-color="{{ icon_main }}"/>
      <stop offset="1" stop-color="{{ icon_main_end }}"/>
    </linearGradient>
  </defs>
  <path d="M80 150L256 250L432 150V346L256 446L80 346Z" fill-rule="evenodd" fill="{{ icon_shadow }}" transform="translate(0 10)"/>
  <path d="M80 150L256 250L432 150V346L256 446L80 346Z" fill-rule="evenodd" fill="{{ icon_ink }}"/>
  <path d="M432 150L256 250V446L432 346Z" fill-rule="evenodd" fill="{{ icon_shadow }}" opacity=".25"/>
  <path d="M256 50L432 150V200L373 233V267L315 300V266L256 300L197 266V300L139 267V233L80 200V150Z" fill-rule="evenodd" fill="url(#main)"/>
  <path d="M80 150L256 250L432 150V200L373 233V267L315 300V266L256 300L197 266V300L139 267V233L80 200Z" fill-rule="evenodd" fill="{{ icon_shadow }}" opacity=".2"/>
</svg>
