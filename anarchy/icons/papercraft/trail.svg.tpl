<svg xmlns="http://www.w3.org/2000/svg" width="512" height="512" viewBox="0 0 512 512">
  <title>Anarchy Manual</title>
  <desc>An open manual with Trail's two paw prints walking across its pages, a cover in the main color and a bookmark in the highlight, each piece with a hard shadow, on a transparent background.</desc>
  <defs>
    <linearGradient id="main" x1="0" y1="0" x2="1" y2="1">
      <stop stop-color="{{ icon_main }}"/>
      <stop offset="1" stop-color="{{ icon_main_end }}"/>
    </linearGradient>
    <!-- One of Trail's two paw prints: four toes over a pad. -->
    <path id="paw" d="M-40 -6A12 16 -24 1 0 -16 -14A12 16 -24 1 0 -40 -6ZM-19 -34A12 17 -7 1 0 5 -36A12 17 -7 1 0 -19 -34ZM12 -35A12 17 12 1 0 36 -29A12 17 12 1 0 12 -35ZM30 -4A12 16 28 1 0 52 8A12 16 28 1 0 30 -4ZM4 -8C22 -8 40 18 40 32C40 46 26 48 4 44C-18 48 -32 46 -32 32C-32 18 -14 -8 4 -8Z"/>
  </defs>
  <g transform="translate(256 256) scale(1.168) translate(-256 -280)">
    <!-- The bookmark, hanging out below. -->
    <path d="M342 390H380V456L361 440L342 456Z" fill="{{ icon_shadow }}" transform="translate(0 8)"/>
    <path d="M342 390H380V456L361 440L342 456Z" fill="{{ icon_mark }}"/>
    <!-- The cover; one hard shadow, as Hype's slides. -->
    <rect x="72" y="116" width="368" height="296" rx="23" fill="{{ icon_shadow }}" transform="translate(0 10)"/>
    <rect x="72" y="116" width="368" height="296" rx="23" fill="url(#main)"/>
    <!-- The pages, meeting at the spine. -->
    <path d="M92 122Q92 108 106 108H214Q242 108 256 126Q270 108 298 108H406Q420 108 420 122V372Q420 386 406 386H298Q270 386 256 402Q242 386 214 386H106Q92 386 92 372Z" fill="{{ icon_shadow }}" transform="translate(0 8)"/>
    <path d="M92 122Q92 108 106 108H214Q242 108 256 126Q270 108 298 108H406Q420 108 420 122V372Q420 386 406 386H298Q270 386 256 402Q242 386 214 386H106Q92 386 92 372Z" fill="{{ icon_paper }}"/>
    <path d="M250 120L256 126L262 120V394L256 402L250 394Z" fill="{{ icon_ink }}" opacity=".45"/>
    <!-- What is written there. -->
    <rect x="118" y="142" width="92" height="14" rx="7" fill="{{ icon_ink }}"/>
    <rect x="118" y="170" width="66" height="14" rx="7" fill="{{ icon_ink }}" opacity=".55"/>
    <rect x="302" y="310" width="92" height="14" rx="7" fill="{{ icon_ink }}"/>
    <rect x="302" y="338" width="66" height="14" rx="7" fill="{{ icon_ink }}" opacity=".55"/>
    <!-- The trail: each print is a raised piece. -->
    <g transform="translate(166 296) rotate(14)">
      <use href="#paw" fill="{{ icon_shadow }}" transform="rotate(-14) translate(0 7) rotate(14)"/>
      <use href="#paw" fill="url(#main)"/>
    </g>
    <g transform="translate(340 206) rotate(14)">
      <use href="#paw" fill="{{ icon_shadow }}" transform="rotate(-14) translate(0 7) rotate(14)"/>
      <use href="#paw" fill="url(#main)"/>
    </g>
  </g>
</svg>
