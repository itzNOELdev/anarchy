<svg xmlns="http://www.w3.org/2000/svg" width="512" height="512" viewBox="0 0 512 512">
  <title>Video Downloader</title>
  <desc>A frame of film in the main color with an arrow in paper pointing down.</desc>
  <defs>
    <linearGradient id="main" x1="0" y1="0" x2="1" y2="1">
      <stop stop-color="{{ icon_main }}"/>
      <stop offset="1" stop-color="{{ icon_main_end }}"/>
    </linearGradient>
  </defs>
  <rect x="60" y="74" width="392" height="364" rx="28" fill="{{ icon_shadow }}" transform="translate(0 10)"/>
  <rect x="60" y="74" width="392" height="364" rx="28" fill="url(#main)"/>
  <path d="M60 102Q60 74 88 74H124V438H88Q60 438 60 410ZM388 74H424Q452 74 452 102V410Q452 438 424 438H388Z" fill-rule="evenodd" fill="{{ icon_shadow }}" opacity=".4"/>
  <path d="M78 102H106V130H78ZM78 172H106V200H78ZM78 242H106V270H78ZM78 312H106V340H78ZM78 382H106V410H78ZM406 102H434V130H406ZM406 172H434V200H406ZM406 242H434V270H406ZM406 312H434V340H406ZM406 382H434V410H406Z" fill-rule="evenodd" fill="{{ icon_paper }}"/>
  <path d="M222 126H290V246H350L256 366L162 246H222Z" fill-rule="evenodd" fill="{{ icon_shadow }}" stroke="{{ icon_shadow }}" stroke-width="10" stroke-linejoin="round" transform="translate(0 9)"/>
  <path d="M222 126H290V246H350L256 366L162 246H222Z" fill-rule="evenodd" fill="{{ icon_paper }}" stroke="{{ icon_paper }}" stroke-width="10" stroke-linejoin="round"/>
</svg>
