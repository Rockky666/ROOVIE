import Foundation

struct TMDbPage: Decodable {
    let results: [TMDbTitle]
    let total_pages: Int?
    let total_results: Int?
}
struct TMDbTitle: Decodable {
    struct Genre: Decodable { let id: Int; let name: String }
    struct Country: Decodable { let name: String }
    struct Season: Decodable { let season_number: Int; let episode_count: Int? }
    struct Credit: Decodable {
        let id: Int?; let name: String?; let original_name: String?; let profile_path: String?; let character: String?; let job: String?; let department: String?
        func person(role: String) -> Person { Person(id: id, name: name, enName: original_name, enProfession: role, photo: TMDbTitle.image(profile_path, size: "w185"), description: character) }
    }
    struct Credits: Decodable { let cast: [Credit]?; let crew: [Credit]? }
    struct ExternalIDs: Decodable { let imdb_id: String? }
    struct Video: Decodable { let key: String?; let name: String?; let site: String?; let type: String? }
    struct Videos: Decodable { let results: [Video] }
    struct Provider: Decodable { let provider_name: String; let logo_path: String? }
    struct Region: Decodable {
        let link: String?; let flatrate: [Provider]?; let rent: [Provider]?; let buy: [Provider]?; let free: [Provider]?; let ads: [Provider]?
    }
    struct Providers: Decodable { let results: [String: Region] }
    struct Certification: Decodable { let certification: String? }
    struct ReleaseRegion: Decodable { let iso_3166_1: String; let release_dates: [Certification] }
    struct Releases: Decodable { let results: [ReleaseRegion] }
    struct ContentRating: Decodable { let iso_3166_1: String; let rating: String? }
    struct ContentRatings: Decodable { let results: [ContentRating] }
    let release_dates: Releases?
    let content_ratings: ContentRatings?
    let id: Int
    let media_type: String?
    let title: String?; let name: String?; let original_title: String?; let original_name: String?
    let release_date: String?; let first_air_date: String?
    let overview: String?; let poster_path: String?; let backdrop_path: String?
    let vote_average: Double?; let vote_count: Int?; let original_language: String?
    let genre_ids: [Int]?; let genres: [Genre]?; let production_countries: [Country]?
    let runtime: Int?; let episode_run_time: [Int]?; let seasons: [Season]?
    let budget: Double?; let revenue: Double?; let tagline: String?
    let imdb_id: String?; let external_ids: ExternalIDs?; let credits: Credits?; let videos: Videos?
    let providers: Providers?
    enum CodingKeys: String, CodingKey {
        case release_dates, content_ratings, id, media_type, title, name, original_title, original_name, release_date, first_air_date, overview, poster_path, backdrop_path, vote_average, vote_count, original_language, genre_ids, genres, production_countries, runtime, episode_run_time, seasons, budget, revenue, tagline, imdb_id, external_ids, credits, videos
        case providers = "watch/providers"
    }
    static func image(_ path: String?, size: String) -> String? {
        guard let path, path.hasPrefix("/"), !path.isEmpty else { return nil }
        return "https://image.tmdb.org/t/p/\(size)\(path)"
    }
    func movie(as kind: TMDbMediaType? = nil, region: String = "RU") -> Movie? {
        guard id > 0, id < 1_000_000_000, let kind = kind ?? TMDbMediaType(rawValue: media_type ?? "") else { return nil }
        var movie = Movie(id: Movie.tmdbLocalID(id, type: kind), name: title ?? name, year: Int((release_date ?? first_air_date ?? "").prefix(4)))
        movie.tmdbID = id; movie.tmdbMediaType = kind
        movie.alternativeName = original_title ?? original_name
        movie.description = overview; movie.slogan = tagline
        movie.poster = ImageLinks(url: Self.image(poster_path, size: "w500"), previewUrl: Self.image(poster_path, size: "w342"))
        movie.backdrop = ImageLinks(url: Self.image(backdrop_path, size: "w1280"), previewUrl: Self.image(backdrop_path, size: "w780"))
        movie.tmdbRating = vote_average; movie.tmdbVotes = vote_count
        let ids = Set(genre_ids ?? genres?.map(\.id) ?? [])
        let genreNames: [Int:String] = [28:"боевик",12:"приключения",16:"мультфильм",35:"комедия",80:"криминал",99:"документальный",18:"драма",10751:"семейный",14:"фэнтези",36:"история",27:"ужасы",10402:"музыка",9648:"детектив",10749:"мелодрама",878:"фантастика",10770:"телефильм",53:"триллер",10752:"военный",37:"вестерн",10759:"боевик и приключения",10765:"фантастика и фэнтези"]
        movie.genres = genres?.map { NamedValue(name: $0.name) } ?? ids.sorted().compactMap { genreNames[$0].map { NamedValue(name: $0) } }
        let anime = ids.contains(16) && original_language == "ja"
        if anime { movie.genres = (movie.genres ?? []) + [NamedValue(name: "аниме")] }
        movie.isSeries = kind == .tv
        movie.type = kind == .tv ? "tv-series" : anime ? "anime" : ids.contains(16) ? "cartoon" : "movie"
        movie.movieLength = runtime ?? episode_run_time?.first
        movie.seasonsInfo = seasons?.map { SeasonInfo(number: $0.season_number, episodesCount: $0.episode_count) }
        movie.countries = production_countries?.map { NamedValue(name: $0.name) }
        movie.budget = budget.map { MoneyValue(value: $0, currency: "$") }
        movie.fees = revenue.map { MovieFees(world: MoneyValue(value: $0, currency: "$")) }
        movie.premiere = MoviePremiere(world: release_date ?? first_air_date)
        let certificate = release_dates?.results.first { $0.iso_3166_1 == "RU" }?.release_dates.compactMap(\.certification).first { !$0.isEmpty }
            ?? content_ratings?.results.first { $0.iso_3166_1 == "RU" }?.rating
        if let certificate { movie.ageRating = Int(certificate.filter(\.isNumber)) }
        movie.ratingMpaa = release_dates?.results.first { $0.iso_3166_1 == "US" }?.release_dates.compactMap(\.certification).first { !$0.isEmpty }
        movie.imdbID = imdb_id ?? external_ids?.imdb_id
        let roles = ["Director":"director", "Screenplay":"writer", "Writer":"writer", "Producer":"producer", "Original Music Composer":"composer", "Director of Photography":"operator", "Production Design":"design", "Editor":"editor"]
        movie.persons = (credits?.cast ?? []).map { $0.person(role: "actor") } + (credits?.crew ?? []).compactMap { c in roles[c.job ?? ""].map { c.person(role: $0) } }
        movie.videos = MovieVideos(trailers: videos?.results.filter { $0.site == "YouTube" && $0.type == "Trailer" }.compactMap { v in
            guard let key = v.key, key.allSatisfy({ $0.isLetter || $0.isNumber || $0 == "_" || $0 == "-" }) else { return nil }
            return MovieTrailer(url: "https://www.youtube.com/watch?v=\(key)", name: v.name, site: v.site)
        })
        if let available = providers?.results[region], let link = available.link {
            let all = (available.flatrate ?? []) + (available.rent ?? []) + (available.buy ?? []) + (available.free ?? []) + (available.ads ?? [])
            movie.watchability = Watchability(items: all.map { WatchPlatform(name: $0.provider_name, url: link, logo: ImageLinks(url: Self.image($0.logo_path, size: "w92"))) })
        }
        return movie
    }
}
