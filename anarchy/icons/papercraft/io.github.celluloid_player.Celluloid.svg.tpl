<svg xmlns="http://www.w3.org/2000/svg" width="512" height="512" viewBox="0 0 512 512">
  <title>Celluloid</title>
  <desc>A frame of film in the main color with a play mark and a slider in paper.</desc>
  <defs>
    <linearGradient id="main" x1="0" y1="0" x2="1" y2="1">
      <stop stop-color="{{ icon_main }}"/>
      <stop offset="1" stop-color="{{ icon_main_end }}"/>
    </linearGradient>
  </defs>
  <rect x="60" y="90" width="392" height="332" rx="28" fill="{{ icon_shadow }}" transform="translate(0 10)"/>
  <rect x="60" y="90" width="392" height="332" rx="28" fill="url(#main)"/>
  <path d="M60 118Q60 90 88 90H120V422H88Q60 422 60 394ZM392 90H424Q452 90 452 118V394Q452 422 424 422H392Z" fill-rule="evenodd" fill="{{ icon_shadow }}" opacity=".4"/>
  <path d="M77 112H103V138H77ZM77 176H103V202H77ZM77 242H103V268H77ZM77 308H103V334H77ZM77 374H103V400H77ZM409 112H435V138H409ZM409 176H435V202H409ZM409 242H435V268H409ZM409 308H435V334H409ZM409 374H435V400H409Z" fill-rule="evenodd" fill="{{ icon_paper }}"/>
  <circle cx="256" cy="212" r="74" fill="{{ icon_shadow }}" transform="translate(0 8)"/>
  <circle cx="256" cy="212" r="74" fill="{{ icon_paper }}"/>
  <path d="M235.6 183L289 212L235.6 241Z" fill="url(#main)" stroke="url(#main)" stroke-width="10" stroke-linejoin="round"/>
  <rect x="150" y="346" width="212" height="16" rx="8" fill="{{ icon_paper }}"/>
  <circle cx="216" cy="354" r="20" fill="{{ icon_shadow }}" transform="translate(0 5)"/>
  <circle cx="216" cy="354" r="20" fill="{{ icon_mark }}"/>
</svg>
