<svg xmlns="http://www.w3.org/2000/svg" width="512" height="512" viewBox="0 0 512 512">
  <title>Warehouse</title>
  <desc>Warehouse shelves in the main color with boxes in paper, the highlight and orange.</desc>
  <defs>
    <linearGradient id="main" x1="0" y1="0" x2="1" y2="1">
      <stop stop-color="{{ icon_main }}"/>
      <stop offset="1" stop-color="{{ icon_main_end }}"/>
    </linearGradient>
  </defs>
  <rect x="76" y="58" width="360" height="388" rx="24" fill="{{ icon_shadow }}" transform="translate(0 10)"/>
  <rect x="76" y="58" width="360" height="388" rx="24" fill="url(#main)"/>
  <rect x="106" y="88" width="300" height="146" rx="8" fill="{{ icon_shadow }}" opacity=".75"/>
  <rect x="106" y="262" width="300" height="146" rx="8" fill="{{ icon_shadow }}" opacity=".75"/>
  <rect x="124" y="122" width="112" height="112" rx="8" fill="{{ icon_paper }}"/>
  <rect x="250" y="156" width="132" height="78" rx="8" fill="{{ icon_mark }}"/>
  <rect x="124" y="324" width="128" height="84" rx="8" fill="{{ icon_orange }}"/>
  <rect x="266" y="290" width="112" height="118" rx="8" fill="{{ icon_paper }}"/>
  <path d="M168 122H192V156H168ZM304 156H328V182H304ZM176 324H200V350H176ZM310 290H334V326H310Z" fill-rule="evenodd" fill="{{ icon_ink }}" opacity=".6"/>
</svg>
