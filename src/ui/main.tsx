import "./app.css";

import { mount } from "./app";
import { loadPdfs } from "./load-files";

mount(document.getElementById("app")!, {
    route: () => location.hash.slice(1),
    go: (route, quiet) => (quiet ? history.replaceState(null, "", `#${route}`) : (location.hash = route)),
    listen: (changed) => {
        addEventListener("hashchange", changed);
        return () => removeEventListener("hashchange", changed);
    },
    toTop: () => scrollTo(0, 0),
    hasKeys: () => true,
    web: { loadPdfs },
});
