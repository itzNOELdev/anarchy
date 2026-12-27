<svg xmlns="http://www.w3.org/2000/svg" width="512" height="512" viewBox="0 0 512 512">
  <title>Blender</title>
  <desc>Blender's logo in the theme's colors: its ring and three arms in the main color around a pale eye with a pupil in the highlight, with a hard shadow.</desc>
  <defs>
    <linearGradient id="main" x1="0" y1="0" x2="1" y2="1">
      <stop stop-color="{{ icon_main }}"/>
      <stop offset="1" stop-color="{{ icon_main_end }}"/>
    </linearGradient>
  </defs>
  <g transform="translate(256 256) scale(1.124) translate(-256 -256)">
    <!-- Its silhouette, as one hard shadow, as Hype's slides. -->
    <g transform="translate(0 8)" fill="{{ icon_shadow }}">
      <ellipse cx="312" cy="294" rx="128" ry="116"/>
      <path d="M256 116L404 230M112 208H300M84 350L262 208" fill="none" stroke="{{ icon_shadow }}" stroke-width="48" stroke-linecap="round"/>
    </g>
    <!-- The ring and its arms. -->
    <g fill="url(#main)">
      <path d="M256 92A24 24 0 0 0 241 135L304 184H112A24 24 0 0 0 112 232H194L69 331A24 24 0 0 0 99 369L186 300A128 116 0 1 0 403 212L271 97A24 24 0 0 0 256 92Z"/>
    </g>
    <!-- The eye. -->
    <ellipse cx="312" cy="294" rx="80" ry="70" fill="{{ icon_on_main }}"/>
    <circle cx="312" cy="294" r="42" fill="{{ icon_mark }}"/>
  </g>
</svg>
