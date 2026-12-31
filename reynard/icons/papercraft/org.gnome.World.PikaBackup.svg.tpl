<svg xmlns="http://www.w3.org/2000/svg" width="512" height="512" viewBox="0 0 512 512">
  <title>Pika Backup</title>
  <desc>A stack of coins, the top one a clock turning back, in the main color.</desc>
  <defs>
    <linearGradient id="main" x1="0" y1="0" x2="1" y2="1">
      <stop stop-color="{{ icon_main }}"/>
      <stop offset="1" stop-color="{{ icon_main_end }}"/>
    </linearGradient>
  </defs>
  <path d="M92 212H420V276A164 164 0 0 1 92 276Z" fill-rule="evenodd" fill="{{ icon_shadow }}" transform="translate(0 10)"/>
  <path d="M92 212H420V276A164 164 0 0 1 92 276Z" fill-rule="evenodd" fill="{{ icon_orange }}"/>
  <path d="M92 212H420V242A164 164 0 0 1 92 242Z" fill-rule="evenodd" fill="{{ icon_mark }}"/>
  <circle cx="256" cy="210" r="164" fill="url(#main)"/>
  <path d="M185.5 150.9A92 92 0 1 1 185.5 269.1" fill="none" stroke="{{ icon_on_main }}" stroke-width="26" stroke-linecap="round" stroke-linejoin="round"/>
  <path d="M150 110L196 120L170 176Z" fill-rule="evenodd" fill="{{ icon_on_main }}" stroke="{{ icon_on_main }}" stroke-width="8" stroke-linejoin="round"/>
  <path d="M256 156V216L300 242" fill="none" stroke="{{ icon_on_main }}" stroke-width="24" stroke-linecap="round" stroke-linejoin="round"/>
</svg>
