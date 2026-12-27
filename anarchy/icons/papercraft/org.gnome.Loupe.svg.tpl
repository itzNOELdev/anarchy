<svg xmlns="http://www.w3.org/2000/svg" width="512" height="512" viewBox="0 0 512 512">
  <title>Image Viewer</title>
  <desc>A photo of hills in the main color under a magnifying glass.</desc>
  <defs>
    <linearGradient id="main" x1="0" y1="0" x2="1" y2="1">
      <stop stop-color="{{ icon_main }}"/>
      <stop offset="1" stop-color="{{ icon_main_end }}"/>
    </linearGradient>
  </defs>
  <rect x="72" y="64" width="336" height="336" rx="28" fill="{{ icon_shadow }}" transform="translate(0 10)"/>
  <rect x="72" y="64" width="336" height="336" rx="28" fill="{{ icon_paper }}"/>
  <rect x="102" y="94" width="276" height="246" rx="12" fill="url(#main)"/>
  <circle cx="316" cy="148" r="28" fill="{{ icon_orange }}"/>
  <path d="M102 330V290L184 204L306 340H114Q102 340 102 330Z" fill-rule="evenodd" fill="{{ icon_paper }}" opacity=".8"/>
  <path d="M326 380L410 460" fill="none" stroke="{{ icon_shadow }}" stroke-width="42" stroke-linecap="round" stroke-linejoin="round" transform="translate(0 8)"/>
  <path d="M326 380L410 460" fill="none" stroke="{{ icon_mark }}" stroke-width="42" stroke-linecap="round" stroke-linejoin="round"/>
  <circle cx="264" cy="316" r="78" fill="{{ icon_body }}" stroke="{{ icon_edge }}" stroke-width="3" opacity=".25"/>
  <circle cx="264" cy="316" r="80" fill="none" stroke="{{ icon_shadow }}" stroke-width="26" stroke-linecap="round" stroke-linejoin="round" transform="translate(0 8)"/>
  <circle cx="264" cy="316" r="80" fill="none" stroke="{{ icon_mark }}" stroke-width="26" stroke-linecap="round" stroke-linejoin="round"/>
</svg>
