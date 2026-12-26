<svg xmlns="http://www.w3.org/2000/svg" width="512" height="512" viewBox="0 0 512 512">
  <title>Decibels</title>
  <desc>A paper play mark with a waveform in the main color and the highlight across it.</desc>
  <defs>
    <linearGradient id="main" x1="0" y1="0" x2="1" y2="1">
      <stop stop-color="{{ icon_main }}"/>
      <stop offset="1" stop-color="{{ icon_main_end }}"/>
    </linearGradient>
  </defs>
  <path d="M128 96Q128 66 156 80L420 224Q448 240 420 256L156 420Q128 436 128 404Z" fill-rule="evenodd" fill="{{ icon_shadow }}" stroke="{{ icon_shadow }}" stroke-width="24" stroke-linejoin="round" transform="translate(0 10)"/>
  <path d="M128 96Q128 66 156 80L420 224Q448 240 420 256L156 420Q128 436 128 404Z" fill-rule="evenodd" fill="{{ icon_paper }}" stroke="{{ icon_paper }}" stroke-width="24" stroke-linejoin="round"/>
  <path d="M150 222V278M186 176V324M222 208V292" fill="none" stroke="url(#main)" stroke-width="20" stroke-linecap="round" stroke-linejoin="round"/>
  <path d="M258 156V344M294 214V286M330 232V268" fill="none" stroke="{{ icon_mark }}" stroke-width="20" stroke-linecap="round" stroke-linejoin="round"/>
</svg>
