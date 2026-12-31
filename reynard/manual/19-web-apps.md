# Web Apps

A web app is a website in its own frameless window, with its own entry in the Reynard menu and app launcher and, if you like, its own hotkey. It feels like an app, but it's your browser underneath. Add any site you like; Reynard doesn't install any for you.

## Adding your own

Add a web app using _Install > Web App_ in the Reynard menu (`Super + Space`). It'll ask you for the app name, the app URL, and the icon URL, if it can't retrieve the icon from the site itself. You can get great PNG icons for many popular web apps on [Dashboard Icons](https://dashboardicons.com).

It'll then be accessible through the Reynard menu (`Super + Space`). To give it a hotkey, or change one of the existing ones, go to _Setup > Config > Keybindings_.

If you wish to remove a web app, just go to _Remove > Web App_ in the Reynard menu.

Two things to know:

- It's best to log into all your accounts using a regular browser before using the web apps. The frameless window doesn't work well with 1Password, so it's easier to be logged in already.
- When you're in a web app, you can copy the current URL to the clipboard using `Alt + Shift + L`.

## Good candidates

Sites that work well as web apps include [ChatGPT](https://chatgpt.com), [Grok](https://grok.com), [WhatsApp](https://web.whatsapp.com), [Google Messages](https://messages.google.com/web), [Google Photos](https://photos.google.com), [YouTube](https://youtube.com), [Discord](https://discord.com/app), [Zoom](https://app.zoom.us/wc), and [Spotify](https://open.spotify.com). Add them under _Install > Web App_ and give the ones you use most a hotkey under _Setup > Config > Keybindings_.

## Google apps

Select _Install > Service > Google_ to add Gmail, Calendar, Contacts, Docs, Drive, Meet, Messages, Photos, Sheets, and Slides as web apps, each with its own launcher. Remove the bundle with _Remove > Service > Google_, or remove individual apps with _Remove > Web App_.

## Microsoft apps

Select _Install > Service > Microsoft_ to add Outlook, Word, Excel, PowerPoint, Teams, and OneDrive as web apps. Each app has its own launcher and opens directly, using the commercial Microsoft 365 URLs and your existing browser profile. They open in the same frameless windows as Reynard's other web apps; they do not install the separate Teams for Linux client.

Remove the bundle with _Remove > Service > Microsoft_, or remove individual apps with _Remove > Web App_. You can also install just the apps you want through _Install > Web App_.

### Other Microsoft clouds and work profiles

For a government or sovereign cloud, edit the URL on the `Exec=` line in the relevant launcher under `~/.local/share/applications/`, such as `Microsoft Teams.desktop`, using the URL supplied by your organization. Write any literal `%` in that line as `%%`. Changes apply on the next launch. Running the bundle installer again replaces its launchers with the default URLs.

To keep work sign-ins separate, append a browser data directory to each launcher's `Exec=` line:

```ini
Exec=reynard-launch-webapp "https://teams.cloud.microsoft/" --user-data-dir=/absolute/path/to/work-browser-profile
```

Replace the example directory with an absolute path of your choice and use the same path for all six launchers to share work sign-ins between them. The web apps use Reynard's selected supported browser, falling back to Chromium when the default browser is unsupported.
