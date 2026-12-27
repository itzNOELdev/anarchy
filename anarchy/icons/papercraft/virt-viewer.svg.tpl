<svg xmlns="http://www.w3.org/2000/svg" width="512" height="512" viewBox="0 0 512 512">
  <title>Remote Viewer</title>
  <desc>A monitor showing another computer's window.</desc>
  <defs>
    <linearGradient id="main" x1="0" y1="0" x2="1" y2="1">
      <stop stop-color="{{ icon_main }}"/>
      <stop offset="1" stop-color="{{ icon_main_end }}"/>
    </linearGradient>
  </defs>
  <path d="M216 352H296L310 416H202Z" fill-rule="evenodd" fill="{{ icon_shadow }}" transform="translate(0 6)"/>
  <path d="M216 352H296L310 416H202Z" fill-rule="evenodd" fill="{{ icon_ink }}"/>
  <rect x="164" y="406" width="184" height="28" rx="12" fill="{{ icon_shadow }}" transform="translate(0 8)"/>
  <rect x="164" y="406" width="184" height="28" rx="12" fill="{{ icon_ink }}"/>
  <rect x="52" y="70" width="408" height="290" rx="28" fill="{{ icon_shadow }}" transform="translate(0 10)"/>
  <rect x="52" y="70" width="408" height="290" rx="28" fill="{{ icon_body }}" stroke="{{ icon_edge }}" stroke-width="3"/>
  <rect x="80" y="98" width="352" height="234" rx="14" fill="url(#main)"/>
  <rect x="136" y="140" width="240" height="150" rx="14" fill="{{ icon_shadow }}" transform="translate(0 8)"/>
  <rect x="136" y="140" width="240" height="150" rx="14" fill="{{ icon_paper }}"/>
  <path d="M136 154Q136 140 150 140H362Q376 140 376 154V178H136Z" fill-rule="evenodd" fill="{{ icon_mark }}"/>
  <path d="M164 214H300M164 246H250" fill="none" stroke="{{ icon_ink }}" stroke-width="14" stroke-linecap="round" stroke-linejoin="round"/>
</svg>
