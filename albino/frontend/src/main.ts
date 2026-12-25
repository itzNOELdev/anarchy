import '@fontsource-variable/inter';
import '@fontsource-variable/jetbrains-mono';
import './app.css';
import {mount} from 'svelte';

// App loads on its own. Imported statically, its stores call Wails methods
// before the bundle that holds the Wails runtime has run, the page stops there
// and the window never shows.
const {default: App} = await import('./App.svelte');

export default mount(App, {
    target: document.getElementById('app')!,
});
