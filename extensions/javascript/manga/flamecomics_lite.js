const mangayomiSources = [{
    "id": 1849301278,
    "name": "Flame Comics (Lite)",
    "lang": "en",
    "baseUrl": "https://flamecomics.xyz",
    "apiUrl": "",
    "iconUrl": "https://flamecomics.xyz/favicon.ico",
    "typeSource": "single",
    "itemType": 0,
    "version": "1.0.0",
    "dateFormat": "",
    "dateFormatLocale": "",
    "pkgPath": "javascript/manga/flamecomics_lite.js"
}];

const FLAME_CDN = "https://cdn.flamecomics.xyz/uploads/images/series";

// Flame Comics through the site's Next.js data files. Runs inside the app
// (no extension server), so it works on iPhone and loads quickly everywhere.
class DefaultExtension extends MProvider {
    get supportsLatest() {
        return true;
    }

    getHeaders(url) {
        return { Referer: "https://flamecomics.xyz/" };
    }

    // The data routes are keyed by the site's build id, which changes on
    // every deploy: read it from the homepage and refresh it on a 404.
    async buildId(refresh) {
        if (this._buildId && !refresh) return this._buildId;
        const res = await new Client().get(this.source.baseUrl, this.getHeaders());
        const m = (res.body || "").match(/"buildId":"([^"]+)"/);
        if (!m) throw new Error("Couldn't read Flame Comics' build id");
        this._buildId = m[1];
        return this._buildId;
    }

    async data(path) {
        for (let attempt = 0; attempt < 2; attempt++) {
            const id = await this.buildId(attempt > 0);
            const res = await new Client().get(
                `${this.source.baseUrl}/_next/data/${id}/${path}`,
                this.getHeaders(),
            );
            if (res.statusCode == 404 && attempt == 0) continue;
            if (res.statusCode != 200) throw new Error(`HTTP error ${res.statusCode}`);
            return JSON.parse(res.body).pageProps;
        }
    }

    toManga(s) {
        return {
            name: s.title,
            imageUrl: `${FLAME_CDN}/${s.series_id}/${s.cover}?${s.last_edit}`,
            link: String(s.series_id),
        };
    }

    async browse() {
        return (await this.data("browse.json")).series || [];
    }

    async getPopular(page) {
        if (page > 1) return { list: [], hasNextPage: false };
        const series = (await this.browse()).sort(
            (a, b) => (Number(a.popularityRank) || 1e9) - (Number(b.popularityRank) || 1e9),
        );
        return { list: series.map((s) => this.toManga(s)), hasNextPage: false };
    }

    async getLatestUpdates(page) {
        if (page > 1) return { list: [], hasNextPage: false };
        const series = (await this.data("latest.json")).allSeries || [];
        return { list: series.map((s) => this.toManga(s)), hasNextPage: false };
    }

    async search(query, page, filters) {
        if (page > 1) return { list: [], hasNextPage: false };
        const norm = (t) => (t || "").toLowerCase().replace(/[^a-z0-9 ]/g, "");
        const q = norm(query);
        const series = (await this.browse()).filter((s) => norm(s.title).includes(q));
        return { list: series.map((s) => this.toManga(s)), hasNextPage: false };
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

    list(v) {
        if (Array.isArray(v)) return v;
        if (typeof v == "string" && v.trim().startsWith("[")) {
            try { return JSON.parse(v); } catch (_) {}
        }
        return v ? [String(v)] : [];
    }

    async getDetail(id) {
        id = String(id).replace(/\D/g, "");
        const p = await this.data(`series/${id}.json?id=${id}`);
        const s = p.series;
        const chapters = (p.chapters || [])
            .sort((a, b) => parseFloat(b.chapter) - parseFloat(a.chapter))
            .map((c) => {
                const number = String(parseFloat(c.chapter));
                const title = (c.title || "").trim();
                return {
                    name: `Chapter ${number}${title ? " - " + title : ""}`,
                    url: `${c.series_id}/${c.token}`,
                    dateUpload: String(Number(c.release_date) * 1000),
                };
            });
        const genre = [s.type, ...this.list(s.categories || s.tags)].filter(Boolean);
        return {
            name: s.title,
            imageUrl: this.toManga(s).imageUrl,
            description: (s.description || "").replace(/<[^>]+>/g, "").trim(),
            author: this.list(s.author).join(", "),
            artist: this.list(s.artist).join(", "),
            status: this.toStatus(s.status),
            genre: [...new Set(genre)],
            chapters,
        };
    }

    async getPageList(url) {
        const [seriesId, token] = url.split("/");
        const c = (await this.data(`series/${seriesId}/${token}.json?id=${seriesId}&token=${token}`)).chapter;
        return Object.values(c.images || {}).map((img) => ({
            url: `${FLAME_CDN}/${seriesId}/${token}/${img.name}?${c.release_date}`,
            headers: { Referer: "https://flamecomics.xyz/" },
        }));
    }

    getFilterList() {
        return [];
    }

    getSourcePreferences() {
        return [];
    }
}
