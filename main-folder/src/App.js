import { GoogleOAuthProvider } from '@react-oauth/google';
import { BrowserRouter, Navigate, Outlet, Route, Routes, useLocation, useParams } from 'react-router-dom';
import { AuthProvider, useAuth } from './context/AuthContext';
import { ThemeProvider } from './context/ThemeContext';
import { Bar } from './house/parts';
import ScrollRestoration from './house/ScrollRestoration';
import { Shell } from './house/Shell';
import { Forgot, Reset, SignIn, SignUp } from './screens/Auth';
import Diary from './screens/Diary';
import Film from './screens/Film';
import Home, { UpNext } from './screens/Home';
import Landing from './screens/Landing';
import Legal from './screens/Legal';
import Library from './screens/Library';
import Person from './screens/Person';
import Search, { Browse } from './screens/Search';
import Settings, { Import } from './screens/Settings';
import Show from './screens/Show';
import Stats, { Badges } from './screens/Stats';
import Together, { Accept } from './screens/Together';
import You from './screens/You';

const google = process.env.REACT_APP_GOOGLE_CLIENT_ID;

function SignedIn() {
  const { isAuthenticated } = useAuth(), { pathname, search } = useLocation();
  return isAuthenticated ? <Outlet /> : <Navigate to="/login" replace state={{ from: pathname + search }} />;
}

/** Addresses from the old site still land somewhere sensible. */
const OldList = () => { const { key } = useParams(); return <Navigate to={`/library${LISTS[key] ? `?list=${LISTS[key]}` : ''}`} replace />; };
const LISTS = { watching: 'watching', completed: 'watched', 'watched-films': 'watched', 'watched-tv': 'watched', paused: 'paused', dropped: 'paused', 'favorite-films': 'favourites', 'favorite-tv': 'favourites', 'film-watchlist': 'watchlist', 'tv-watchlist': 'watchlist' };
const OldShow = () => <Navigate to={`/tv/${useParams().id}`} replace />;

export function Pages() {
  return (
    <>
      <ScrollRestoration />
      <Routes>
        <Route path="/" element={<Landing />} />
        <Route path="/login" element={<SignIn />} />
        <Route path="/signup" element={<SignUp />} />
        <Route path="/forgot-password" element={<Forgot />} />
        <Route path="/reset-password" element={<Reset />} />
        <Route path="/privacy" element={<Legal kind="privacy" />} />
        <Route path="/terms" element={<Legal kind="terms" />} />
        <Route element={<SignedIn />}>
          <Route element={<Shell />}>
            <Route path="/home" element={<Home />} />
            <Route path="/up-next" element={<UpNext />} />
            <Route path="/library" element={<Library />} />
            <Route path="/diary" element={<Diary />} />
            <Route path="/search" element={<Search />} />
            <Route path="/browse" element={<Browse />} />
            <Route path="/tv/:id" element={<Show />} />
            <Route path="/movies/:id" element={<Film />} />
            <Route path="/you" element={<You />} />
            <Route path="/you/stats" element={<Stats />} />
            <Route path="/you/badges" element={<Badges />} />
            <Route path="/settings" element={<Settings />} />
            <Route path="/import" element={<Import />} />
            <Route path="/together" element={<Together />} />
            <Route path="/with/:code" element={<Accept />} />
            <Route path="/person/:id" element={<Person />} />
          </Route>
        </Route>
        <Route path="/profile" element={<Navigate to="/you" replace />} />
        <Route path="/profile/stats" element={<Navigate to="/you/stats" replace />} />
        <Route path="/profile/lists/:key" element={<OldList />} />
        <Route path="/tv/library" element={<Navigate to="/library?list=watching" replace />} />
        <Route path="/tv/library/:key" element={<OldList />} />
        <Route path="/tv/:id/continue" element={<OldShow />} />
        <Route path="/tv/:id/:season/episodes" element={<OldShow />} />
        <Route path="/movies" element={<Navigate to="/search?type=films" replace />} />
        <Route path="/tv" element={<Navigate to="/search?type=shows" replace />} />
        <Route path="*" element={<Navigate to="/" replace />} />
      </Routes>
      <Bar />
    </>
  );
}

export default function App() {
  const app = (
    <BrowserRouter>
      <ThemeProvider><AuthProvider><Pages /></AuthProvider></ThemeProvider>
    </BrowserRouter>
  );
  return google ? <GoogleOAuthProvider clientId={google}>{app}</GoogleOAuthProvider> : app;
}
