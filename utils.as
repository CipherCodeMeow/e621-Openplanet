class Tags{
    array<string> tags;
    int page;
    Tags(array<string> s, int p){
        tags = s;
        page = p;
    }
    string toUrl(){
        array<string> all = {"-animated", "-video"};
        if (Setting_SafeOnly) all.InsertLast("rating:general");
        for (uint i = 0; i < this.tags.Length; i++){
            if (this.tags[i] != "") all.InsertLast(this.tags[i]);
        }
        string r;
        for (uint i = 0; i < all.Length; i++){
            if (i > 0) r += "+";
            r += Net::UrlEncode(all[i]);
        }
        return r;
    }
};

// Gelbooru's API returns tags (and a few other strings) HTML-escaped.
string HtmlUnescape(const string &in s){
    return s.Replace("&#039;", "'").Replace("&quot;", "\"").Replace("&lt;", "<").Replace("&gt;", ">").Replace("&amp;", "&");
}

string JsonStr(Json::Value j, const string &in key){
    if (!j.HasKey(key)) return "";
    Json::Value v = j[key];
    if (v.GetType() == Json::Type::String){ string r = v; return r; }
    if (v.GetType() == Json::Type::Number){ int64 n = v; return "" + n; }
    return "";
}

int64 JsonInt(Json::Value j, const string &in key){
    if (!j.HasKey(key)) return 0;
    Json::Value v = j[key];
    if (v.GetType() == Json::Type::Number){ int64 n = v; return n; }
    if (v.GetType() == Json::Type::String){ string str = v; return Text::ParseInt64(str); }
    return 0;
}

// Gelbooru tag types, as returned by the tag API
const int TAGTYPE_GENERAL = 0;
const int TAGTYPE_ARTIST = 1;
const int TAGTYPE_COPYRIGHT = 3;
const int TAGTYPE_CHARACTER = 4;
const int TAGTYPE_META = 5;

/**
 * Post is the class representing a Gelbooru post, with tags, the image, etc.
 * Gelbooru only gives the tags as one string without categories, so the categories
 * are fetched from the tag API in the background once the post is opened.
 */
class Post{
    uint64 id;
    string fileUrl;
    string sampleUrl;
    string ext;
    string rating;
    int score;
    int width;
    int height;
    array<string> allTags;
    array<string> artist;
    array<string> copyright;
    array<string> character;
    array<string> general;
    array<string> meta;
    bool tagTypesRequested = false;
    bool tagTypesLoaded = false;
    bool isZoomed = false;
    float zoom = 1.0;

    Post(){}
    Post(Json::Value j){
        id = uint64(JsonInt(j, "id"));
        fileUrl = JsonStr(j, "file_url");
        sampleUrl = JsonStr(j, "sample_url");
        if (sampleUrl == "") sampleUrl = fileUrl; // no sample when the image is already small
        rating = JsonStr(j, "rating");
        score = int(JsonInt(j, "score"));
        width = int(JsonInt(j, "width"));
        height = int(JsonInt(j, "height"));

        auto parts = JsonStr(j, "image").Split(".");
        ext = parts[parts.Length-1].ToLower();

        auto split = JsonStr(j, "tags").Split(" ");
        for (uint i = 0; i < split.Length; i++){
            if (split[i] != "") allTags.InsertLast(HtmlUnescape(split[i]));
        }
        general = allTags; // until the categories are known
    }

    bool isDisplayable(){
        return fileUrl != "" && (ext == "png" || ext == "jpg" || ext == "jpeg");
    }

    string getUrl(){ return fileUrl; }
    string getSampleUrl(){ return sampleUrl; }
    string getPostUrl(){ return "https://gelbooru.com/index.php?page=post&s=view&id=" + id; }
    uint64 getId(){ return id; }

    void requestTagTypes(){
        if (tagTypesRequested) return;
        tagTypesRequested = true;
        startnew(CoroutineFunc(this.FetchTagTypesAsync));
    }

    void FetchTagTypesAsync(){
        dictionary types;
        const uint CHUNK = 100;
        for (uint start = 0; start < allTags.Length; start += CHUNK){
            string names;
            uint end = start + CHUNK;
            if (end > allTags.Length) end = allTags.Length;
            for (uint i = start; i < end; i++){
                if (i > start) names += " ";
                names += allTags[i];
            }
            auto json = ApiGet(GELBOORU_BASE + "&s=tag&q=index&limit=" + CHUNK + "&names=" + Net::UrlEncode(names));
            auto tagList = JsonList(json, "tag");
            for (uint t = 0; t < tagList.Length; t++){
                types.Set(HtmlUnescape(JsonStr(tagList[t], "name")), JsonInt(tagList[t], "type"));
            }
        }

        array<string> g, a, co, ch, m;
        for (uint i = 0; i < allTags.Length; i++){
            int64 type = TAGTYPE_GENERAL;
            types.Get(allTags[i], type);
            if (type == TAGTYPE_ARTIST) a.InsertLast(allTags[i]);
            else if (type == TAGTYPE_COPYRIGHT) co.InsertLast(allTags[i]);
            else if (type == TAGTYPE_CHARACTER) ch.InsertLast(allTags[i]);
            else if (type == TAGTYPE_META) m.InsertLast(allTags[i]);
            else g.InsertLast(allTags[i]);
        }
        general = g; artist = a; copyright = co; character = ch; meta = m;
        tagTypesLoaded = true;
    }

    /**
     * if formatted is true, will return colored and verbose output
     * else, will return the raw rating (general, sensitive, questionable, explicit)
     */
    string getRating(bool formatted){
        if (!formatted) return rating;
        if (rating == "general") return "\\$0f0General";
        if (rating == "sensitive") return "\\$9c0Sensitive";
        if (rating == "questionable") return "\\$cc1Questionable";
        if (rating == "explicit") return "\\$f00Explicit";
        return rating;
    }
};



bool ColoredButton(const string &in text, vec4 rgb, vec2 size){
    UI::PushStyleColor(UI::Col::Button, rgb);
    UI::PushStyleColor(UI::Col::ButtonHovered, rgb);
    UI::PushStyleColor(UI::Col::ButtonActive, rgb);
    bool r = UI::Button(text, size);
    UI::PopStyleColor(3);
    return r;
}

void renderTagList(const array<string> &in tags, vec4 rgb){
    for(uint tagindex = 0; tagindex<tags.Length; tagindex++){
        string tag = tags[tagindex];
        int buttonWidth = Draw::MeasureString(tag).x + BUTTON_PADDING.x + 14;
        if(buttonWidth >= spaceAvailable){
            UI::NewLine();
            spaceAvailable = UI::GetWindowSize().x;
        }
        if(ColoredButton(tag, rgb,Draw::MeasureString(tag)+BUTTON_PADDING))print(tag);
        spaceAvailable -= buttonWidth;
        UI::SameLine();
    }
}
