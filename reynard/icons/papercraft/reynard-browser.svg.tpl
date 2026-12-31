<svg xmlns="http://www.w3.org/2000/svg" width="512" height="512" viewBox="0 0 512 512">
  <title>Browser</title>
  <desc>A globe seen from the front: a disc in the main color with meridians and parallels, a highlight band at its equator, with a hard shadow.</desc>
  <defs>
    <linearGradient id="main" x1="0" y1="0" x2="1" y2="1">
      <stop stop-color="{{ icon_main }}"/>
      <stop offset="1" stop-color="{{ icon_main_end }}"/>
    </linearGradient>
  </defs>
  <g transform="translate(256 256) scale(1.2) translate(-256 -256)">
    <!-- The globe; one hard shadow, as Hype's slides. -->
    <circle cx="256" cy="256" r="168" fill="{{ icon_shadow }}" transform="translate(0 10)"/>
    <circle cx="256" cy="256" r="168" fill="url(#main)"/>
    <g>
      <!-- The equator, in the highlight. -->
      <path d="M88.8 272C88.3 266.7 88 261.4 88 256C88 250.6 88.3 245.3 88.8 240H423.2C423.7 245.3 424 250.6 424 256C424 261.4 423.7 266.7 423.2 272H88.8Z" fill="{{ icon_mark_on_main }}"/>
      <!-- Meridians and parallels. -->
      <g fill="none" stroke="{{ icon_shadow }}" stroke-width="14" opacity=".35">
        <ellipse cx="256" cy="256" rx="72" ry="162"/>
        <path d="M256 88V424M109 176H403M109 336H403"/>
      </g>
    </g>
  </g>
</svg>
