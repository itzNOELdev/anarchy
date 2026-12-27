<svg xmlns="http://www.w3.org/2000/svg" width="512" height="512" viewBox="0 0 512 512">
  <title>File Roller</title>
  <desc>A box in the main color closed with a zip in paper.</desc>
  <defs>
    <linearGradient id="main" x1="0" y1="0" x2="1" y2="1">
      <stop stop-color="{{ icon_main }}"/>
      <stop offset="1" stop-color="{{ icon_main_end }}"/>
    </linearGradient>
  </defs>
  <g transform="translate(256 254) scale(1.024) translate(-256 -254)">
    <rect x="66" y="72" width="380" height="366" rx="28" fill="{{ icon_shadow }}" transform="translate(0 10)"/>
    <rect x="66" y="72" width="380" height="366" rx="28" fill="url(#main)"/>
    <path d="M66 250H446V410Q446 438 418 438H94Q66 438 66 410Z" fill-rule="evenodd" fill="{{ icon_shadow }}" opacity=".25"/>
    <rect x="232" y="72" width="48" height="230" fill="{{ icon_ink }}"/>
    <path d="M232 92H262V108H232ZM250 118H280V134H250ZM232 144H262V160H232ZM250 170H280V186H250ZM232 196H262V212H232ZM250 222H280V238H250Z" fill-rule="evenodd" fill="{{ icon_paper }}"/>
    <rect x="224" y="246" width="64" height="40" rx="10" fill="{{ icon_shadow }}" transform="translate(0 7)"/>
    <rect x="224" y="246" width="64" height="40" rx="10" fill="{{ icon_mark }}"/>
    <path d="M240 280H272L280 344Q280 358 256 358T232 344ZM256 324A10 10 0 1 0 256 344A10 10 0 1 0 256 324Z" fill-rule="evenodd" fill="{{ icon_shadow }}" transform="translate(0 7)"/>
    <path d="M240 280H272L280 344Q280 358 256 358T232 344ZM256 324A10 10 0 1 0 256 344A10 10 0 1 0 256 324Z" fill-rule="evenodd" fill="{{ icon_mark }}"/>
  </g>
</svg>
