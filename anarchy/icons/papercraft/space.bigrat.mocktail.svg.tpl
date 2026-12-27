<svg xmlns="http://www.w3.org/2000/svg" width="512" height="512" viewBox="0 0 512 512">
  <title>Mocktail</title>
  <desc>A tilted tile folded from the main color and the highlight, with a square hole.</desc>
  <defs>
    <linearGradient id="main" x1="0" y1="0" x2="1" y2="1">
      <stop stop-color="{{ icon_main }}"/>
      <stop offset="1" stop-color="{{ icon_main_end }}"/>
    </linearGradient>
  </defs>
  <path d="M114 78H398Q428 78 428 108V392Q428 422 398 422H114Q84 422 84 392V108Q84 78 114 78ZM216 210V290H296V210Z" fill-rule="evenodd" fill="{{ icon_shadow }}" transform="translate(0 10) rotate(15 256 250)"/>
  <path d="M114 78H398Q428 78 428 108V392Q428 422 398 422H114Q84 422 84 392V108Q84 78 114 78ZM216 210V290H296V210Z" fill-rule="evenodd" fill="url(#main)" transform="rotate(15 256 250)"/>
  <path d="M428 206V392Q428 422 398 422H212L296 338V290Z" fill-rule="evenodd" fill="{{ icon_mark_on_main }}" transform="rotate(15 256 250)"/>
  <path d="M428 392Q428 422 398 422H320L428 314Z" fill-rule="evenodd" fill="{{ icon_orange }}" transform="rotate(15 256 250)"/>
</svg>
