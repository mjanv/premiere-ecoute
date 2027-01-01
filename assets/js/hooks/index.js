import { CopyToClipboard } from "./copy_to_clipboard";
import { FileDownload } from "./file_download";
import { OpenUrl } from "./open_url";
import { PlaylistStorage } from "./playlist_storage";
import { Carousel } from "./carousel";
import { ClickOutside } from "./click_outside";
import { AutoDismissFlash } from "./auto_dismiss_flash";
import { NextTrackTimer } from "./next_track_timer";
import { VisibilityDropdown } from "./visibility_dropdown";
import { SidebarCollapse } from "./sidebar_collapse";
import { AriadneThread } from "./ariadne_thread";
import { ScrollCarousel } from "./scroll_carousel";
import VegaLite from "./vegalite";
import { MotionDemo } from "./motion_demo";
import { LikeHeart } from "./like_heart";
import { BarBounce } from "./bar_bounce";
import { BackLink } from "./back_link";
import { ScrollToActive } from "./scroll_to_active";
import { ClampText } from "./clamp_text";
import { AgendaTicker } from "./agenda_ticker";
import { Microphone } from "./microphone";
import { Drawer } from "./drawer";
import { WikipediaDrawer } from "./wikipedia_drawer";
import { PlaySound } from "./play_sound";
import { ShareButton } from "./share_button";
import { AnalyticsChart } from "./analytics_chart";
import { NoteHud } from "./note_hud";
import { AudioPlayer } from "./audio_player";
import { YoutubePlayer } from "./youtube_player";
import { ClipProgressBar } from "./clip_progress_bar";
import { DitherSwap } from "./dither_swap";
import { PaperTexture } from "./paper_texture";
import { HalftoneGrain } from "./halftone_grain";
import { PickDrag } from "./pick_drag";
import { PixelCanvas } from "./pixel_canvas";
import { PixelProgress } from "./pixel_progress";
import { LiquidField } from "./liquid_field";
import { LightVeils } from "./light_veils";
import { FilmGrain } from "./film_grain";
import { StarField } from "./star_field";
import { FitSvgText } from "./fit_svg_text";
import { ClipVolumeBar } from "./clip_volume_bar";
import { WrappedRenders } from "../wrapped";
import { Homepage } from "../homepage";

export const Hooks = {
  AutoDismissFlash: AutoDismissFlash,
  CopyToClipboard: CopyToClipboard,
  OpenUrl: OpenUrl,
  FileDownload: FileDownload,
  PlaylistStorage: PlaylistStorage,
  Carousel: Carousel,
  ClickOutside: ClickOutside,
  NextTrackTimer: NextTrackTimer,
  VisibilityDropdown: VisibilityDropdown,
  SidebarCollapse: SidebarCollapse,
  AriadneThread: AriadneThread,
  ScrollCarousel: ScrollCarousel,
  VegaLite: VegaLite,
  MotionDemo: MotionDemo,
  LikeHeart: LikeHeart,
  BarBounce: BarBounce,
  BackLink: BackLink,
  ScrollToActive: ScrollToActive,
  ClampText: ClampText,
  AgendaTicker: AgendaTicker,
  Microphone: Microphone,
  Drawer: Drawer,
  WikipediaDrawer: WikipediaDrawer,
  PlaySound: PlaySound,
  ShareButton: ShareButton,
  AnalyticsChart: AnalyticsChart,
  NoteHud: NoteHud,
  AudioPlayer: AudioPlayer,
  YoutubePlayer: YoutubePlayer,
  ClipProgressBar: ClipProgressBar,
  DitherSwap: DitherSwap,
  PaperTexture: PaperTexture,
  HalftoneGrain: HalftoneGrain,
  PickDrag: PickDrag,
  PixelCanvas: PixelCanvas,
  PixelProgress: PixelProgress,
  LiquidField: LiquidField,
  LightVeils: LightVeils,
  FilmGrain: FilmGrain,
  StarField: StarField,
  FitSvgText: FitSvgText,
  ClipVolumeBar: ClipVolumeBar,
  Homepage: Homepage,
  ...WrappedRenders
};