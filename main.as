bool browserShown = false;
bool loading = false;
string inputTags = "";
array<Post@> openPosts;
int spaceAvailable;
int newTab=-1;
int currentPage = 1;
const vec4 TAG_ARTIST = vec4(0.7, 0.1, 0.1, 1);
const vec4 TAG_COPYRIGHT = vec4(0.9, 0.0, 0.7, 1);
const vec4 TAG_CHARACTER = vec4(0.1, 0.9, 0.1, 1);
const vec4 TAG_GENERAL = vec4(0.3, 0.3, 1, 1);
const vec4 TAG_META = vec4(0.8, 0.5, 0.0, 1);
const vec2 BUTTON_PADDING = vec2(12, 12);
UI::Font@ bigFont;
UI::Font@ sideFont;

void Main(){
    if(Setting_FirstTimeUse){
        Setting_FirstTimeUse=false;
        UI::ShowNotification(Icons::Camera + " Gelbooru browser", "Please head to the settings to enable the plugin!", UI::HSV(0.33, 0.33, 0.33), 10000);
    }
    if (!Setting_isOverEighteen) return;
    @bigFont = UI::LoadFont("DroidSans-Bold.ttf", 32);
    @sideFont = UI::LoadFont("DroidSans.ttf", 22);
    print("Hello world!");
}

void RenderMenu(){
    if (!Setting_isOverEighteen) return;
    if(UI::MenuItem(Icons::Camera+" Gelbooru browser window", "", browserShown)){
        browserShown = !browserShown;
    }
}

void Render(){
    if (!Setting_isOverEighteen) return;
    if (!browserShown) return;

    UI::SetNextWindowSize(Window_Size.x, Window_Size.y);
    UI::SetNextWindowPos(50, 50);
    if (UI::Begin(Icons::Camera + " Gelbooru browser", browserShown, UI::WindowFlags::NoCollapse | UI::WindowFlags::HorizontalScrollbar)){
        Window_Size = UI::GetWindowSize();
        UI::BeginTabBar("Tabs");
        if(UI::BeginTabItem(Icons::Search + " Browse")){
            inputTags = UI::InputText("Enter some tags", inputTags, 0);
            UI::SameLine();
            bool clicked = false;
            if(UI::Button("Search") || UI::IsKeyPressed(UI::Key::Enter)){
                clicked = true;
                currentPage=1;
            }
            if (loading){
                UI::Text("Loading...");
            } else if (lastError != ""){
                UI::Text("\\$f00" + lastError);
                if (UI::Button("Retry")) clicked = true;
            } else if (!hasSearched){
                UI::Text("Nothing there!");
            } else if (searchResults.Length == 0){
                UI::Text("No results!");
            } else {
                if(UI::BeginTable("images", Window_ImagesPerRow)){
                    for (uint i = 0; i < searchResults.Length; i++){
                        auto post = searchResults[i];
                        if (!post.isDisplayable()) continue;
                        UI::TableNextColumn();
                        auto img = Images::CachedFromURL(Setting_LowResImages ? post.getSampleUrl() : post.getUrl());
                        if (img.m_texture !is null){
                            vec2 thumbSize = img.m_texture.GetSize();
                            UI::Image(img.m_texture, vec2(
                                UI::GetWindowSize().x/Window_ImagesPerRow - Window_ImageGap,
                                thumbSize.y * ((UI::GetWindowSize().x/Window_ImagesPerRow - 30)/thumbSize.x)
                            ));
                            if (UI::IsItemClicked()){
                                bool add=true;
                                for(uint p = 0; p<openPosts.Length; p++){
                                    if (openPosts[p].getId()==post.getId()){
                                        add=false;
                                        newTab=p;
                                    }
                                }
                                if(add){
                                    post.requestTagTypes();
                                    openPosts.InsertLast(post);
                                    newTab=openPosts.Length-1;
                                }
                            }
                        } else {
                            UI::Text("Image is loading...");
                        }
                    }
                    UI::EndTable();
                }
                UI::BeginDisabled(currentPage == 1);
                if(UI::Button("Previous")){
                    currentPage--;
                    clicked=true;
                }
                UI::EndDisabled();
                UI::SameLine();
                UI::BeginDisabled(currentPage * Query_searchLimit >= totalCount);
                if(UI::Button("Next")){
                    clicked=true;
                    currentPage++;
                }
                UI::EndDisabled();
                UI::SameLine();
                UI::Text("Page " + currentPage + " (" + totalCount + " posts)");
            }
            if (clicked && !loading){
                array<string> searchTags = inputTags.Split(" ");
                auto tagsBox = Tags(searchTags, currentPage);
                startnew(SearchAsync, tagsBox); 
            }
            UI::EndTabItem();
        }
        for(uint i = 0; i<openPosts.Length; i++){
            bool open = true;
            string name = "#" + openPosts[i].getId();
            if (name=="#") continue;
            if(UI::BeginTabItem(name, open, newTab==i?UI::TabItemFlags::SetSelected:0)){
                if(newTab>-1)newTab=-1;
                if (!openPosts[i].isZoomed){
                    if(UI::BeginTable("postpage", 2, UI::TableFlags::SizingStretchProp)){
                        UI::TableSetupColumn("", UI::TableColumnFlags::WidthFixed);
                        UI::TableSetupColumn("", UI::TableColumnFlags::WidthFixed);
                        UI::TableNextColumn();
                        auto img = Images::CachedFromURL(Setting_LowResImages ? openPosts[i].getSampleUrl() : openPosts[i].getUrl());
                        if (img.m_texture !is null){
                            vec2 thumbSize = img.m_texture.GetSize();
                            float ratio = Math::Min((UI::GetWindowSize().x / 1.5)/thumbSize.x, (UI::GetWindowSize().y - 100) /thumbSize.y);
                            UI::Image(img.m_texture, vec2(
                                thumbSize.x * ratio,
                                thumbSize.y * ratio
                            ));
                        } else {
                            UI::Text("Image is loading...");
                        }
                        if(UI::IsItemClicked()){
                            openPosts[i].isZoomed = true;
                        }
                        UI::TableNextColumn();
                        UI::PushFont(bigFont);
                        UI::Text(name);
                        UI::PopFont();
                        UI::PushFont(sideFont);
                        auto artists = openPosts[i].artist;
                        if (artists.Length > 0){
                            UI::Text("Artist" + (artists.Length > 1 ? "s : " : " : ") + string::Join(artists, ", "));
                        }
                        int score = openPosts[i].score;
                        UI::Text("Score : " + (score > 0 ? "\\$0f0" : (score < 0 ? "\\$f00" : "\\$bb0")) + score);
                        UI::Text("Rating : " + openPosts[i].getRating(true));

                        UI::Text("Size : " + openPosts[i].width + "x" + openPosts[i].height);
                        if (!openPosts[i].tagTypesLoaded) UI::Text("\\$888Loading tag categories...");

                        UI::PopFont();

                        if (UI::Button("Open in browser")){
                            OpenBrowserURL(openPosts[i].getPostUrl());
                        }
                        UI::SameLine();
                        if(UI::Button("Copy Image Link")){
                            IO::SetClipboard(openPosts[i].getUrl());
                        }

                        
    
                        UI::EndTable();
                    }
                    spaceAvailable = UI::GetWindowSize().x;
                    
                    renderTagList(openPosts[i].artist, TAG_ARTIST);
                    renderTagList(openPosts[i].copyright, TAG_COPYRIGHT);
                    renderTagList(openPosts[i].character, TAG_CHARACTER);
                    renderTagList(openPosts[i].general, TAG_GENERAL);
                    renderTagList(openPosts[i].meta, TAG_META);
                    
                    
                    UI::EndTabItem();
                } else {
                    openPosts[i].zoom = Zoom::Render(openPosts[i].zoom);
                    auto img = Images::CachedFromURL(openPosts[i].getUrl());
                    if (img.m_texture !is null){
                        vec2 thumbSize = img.m_texture.GetSize();
                        UI::Image(img.m_texture, vec2(
                            thumbSize.x * openPosts[i].zoom,
                            thumbSize.y * openPosts[i].zoom
                        ));
                        if (UI::IsItemClicked()){
                            openPosts[i].isZoomed = false;
                        }
                    } else {
                        UI::Text("Image is loading...");
                    }
                    UI::EndTabItem();
                }
            }
            if (!open){
                openPosts.RemoveAt(i--);
            }
        }
        UI::EndTabBar();
    }
    UI::End();
}