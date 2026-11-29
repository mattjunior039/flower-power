const mangayomiSources = [{
    "id": 1849301277,
    "name": "Asura Scans (Lite)",
    "lang": "en",
    "baseUrl": "https://asurascans.com",
    "apiUrl": "https://api.asurascans.com/api",
    "iconUrl": "https://asurascans.com/favicon.ico",
    "typeSource": "single",
    "itemType": 0,
    "version": "1.0.0",
    "dateFormat": "",
    "dateFormatLocale": "",
    "pkgPath": "javascript/manga/asurascans_lite.js"
}];

// Asura Scans through its public JSON API. Runs inside the app (no extension
// server), so it works on iPhone and loads quickly everywhere.
class DefaultExtension extends MProvider {
    get supportsLatest() {
        return true;
    }

    getHeaders(url) {
        return { Referer: "https://asurascans.com/" };
    }

    async json(url) {
        const res = await new Client().get(url, {
            Referer: "https://asurascans.com/",
            Accept: "application/json",
        });
        if (res.statusCode != 200) {
            throw new Error(`HTTP error ${res.statusCode}`);
        }
        return JSON.parse(res.body);
    }

    async seriesPage(page, sort, query) {
        const limit = 20;
        let url = `${this.source.apiUrl}/series?offset=${(page - 1) * limit}&limit=${limit}`;
        if (sort) url += `&sort=${sort}`;
        if (query) url += `&search=${encodeURIComponent(query)}`;
        const d = await this.json(url);
        const list = (d.data || []).map((s) => ({
            name: s.title,
            imageUrl: s.cover,
            link: s.slug,
        }));
        return { list, hasNextPage: !!(d.meta && d.meta.has_more) };
    }

    async getPopular(page) {
        return this.seriesPage(page, "popular", "");
    }

    async getLatestUpdates(page) {
        return this.seriesPage(page, "latest", "");
    }

    async search(query, page, filters) {
        return this.seriesPage(page, "", query.trim());
    }

    toStatus(status) {
        switch ((status || "").toLowerCase()) {
            case "ongoing": return 0;
            case "completed": return 1;
            case "hiatus": return 2;
            case "dropped": return 3;
            default: return 5;
        }
    }

    // Free now: not premium, or premium whose early access has ended.
    isReadable(ch, now) {
        if (!ch.is_premium) return true;
        const until = Date.parse(ch.early_access_until || "");
        return !isNaN(until) && until <= now;
    }

    async getDetail(slug) {
        slug = slug.replace(/^\/+|\/+$/g, "").split("/").pop();
        const [info, chapterList] = await Promise.all([
            this.json(`${this.source.apiUrl}/series/${slug}`),
            this.json(`${this.source.apiUrl}/series/${slug}/chapters`),
        ]);
        // Some endpoints wrap their payload in "data", others don't.
        const infoBody = info.data || info;
        const s = infoBody.series || infoBody;
        const now = Date.now();
        const chapterItems = Array.isArray(chapterList) ? chapterList : (chapterList.data || []);
        const chapters = chapterItems
            .filter((c) => this.isReadable(c, now))
            .sort((a, b) => Number(b.number) - Number(a.number))
            .map((c) => {
                const number = String(c.number);
                const title = (c.title || "").trim();
                const date = Date.parse(c.published_at || c.created_at || "");
                return {
                    name: `Chapter ${number}${title ? " - " + title : ""}`,
                    url: `${slug}/${number}`,
                    dateUpload: isNaN(date) ? String(now) : String(date),
                };
            });
        const genres = Array.isArray(s.genres) ? s.genres.map((g) => g.name || g) : [];
        return {
            name: s.title,
            imageUrl: s.cover,
            description: (s.description || "").replace(/<[^>]+>/g, "").trim(),
            author: s.author || "",
            artist: s.artist || "",
            status: this.toStatus(s.status),
            genre: genres,
            chapters,
        };
    }

    async getPageList(url) {
        const i = url.lastIndexOf("/");
        const slug = url.substring(0, i);
        const number = url.substring(i + 1);
        const r = await this.json(`${this.source.apiUrl}/series/${slug}/chapters/${number}`);
        const d = r.data || r;
        if (d.is_locked) {
            throw new Error("This chapter is still in early access.");
        }
        return ((d.chapter && d.chapter.pages) || []).map((p) => ({
            url: p.url,
            headers: { Referer: "https://asurascans.com/" },
        }));
    }

    getFilterList() {
        return [];
    }

    getSourcePreferences() {
        return [];
    }
}
