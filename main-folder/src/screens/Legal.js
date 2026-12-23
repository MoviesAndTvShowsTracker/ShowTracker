import { useAuth } from '../context/AuthContext';
import { useTitle } from '../house/parts';
import { Footer, OpenTop } from '../house/Shell';

const copy = {
  privacy: {
    title: 'Privacy',
    updated: 'November 18, 2026',
    body: (
      <>
        <p>Marquee (“we”) is a personal film and TV watch diary. This policy explains what we collect and how we use it.</p>
        <h2 className="section">Information we collect</h2>
        <ul className="dots">
          <li>Account details you provide (email, name, password or Google sign-in identifiers).</li>
          <li>Diary data you create (watched titles, episode progress, ratings, favorites, watchlists, imports).</li>
          <li>Technical data needed to run the service (authentication tokens, device tokens if you enable notifications).</li>
        </ul>
        <h2 className="section">How we use information</h2>
        <p>
          We use your data only to operate Marquee: sign you in, sync your diary across devices, show stats, and improve
          reliability. We do not sell your personal data.
        </p>
        <h2 className="section">Third parties</h2>
        <p>
          Show and movie metadata and images come from{' '}
          <a className="link" href="https://www.themoviedb.org/" target="_blank" rel="noreferrer">
            TMDB
          </a>
          . Sign-in may use Google. Hosting and email providers process data as needed to run the service.
        </p>
        <h2 className="section">Retention &amp; deletion</h2>
        <p>
          You can delete your account in Marquee (Settings → Delete account). That removes your account and associated
          diary data from our servers.
        </p>
        <h2 className="section">Contact</h2>
        <p>
          Questions:{' '}
          <a className="link" href="mailto:jprajapati2014@gmail.com">
            jprajapati2014@gmail.com
          </a>
        </p>
      </>
    ),
  },
  terms: {
    title: 'Terms',
    updated: 'November 18, 2026',
    body: (
      <>
        <p>By using Marquee you agree to these terms.</p>
        <h2 className="section">The service</h2>
        <p>
          Marquee is a personal watch diary for films and TV. Features may change as we improve the product.
        </p>
        <h2 className="section">Your account</h2>
        <ul className="dots">
          <li>You are responsible for keeping your sign-in credentials secure.</li>
          <li>You must provide accurate information and use the service lawfully.</li>
          <li>You may delete your account at any time from Settings.</li>
        </ul>
        <h2 className="section">Your content</h2>
        <p>
          You own your diary entries. You grant us permission to store and display them so the app can work for you.
        </p>
        <h2 className="section">Third-party content</h2>
        <p>
          Titles, artwork, and related metadata are provided by TMDB and other sources. Marquee is not endorsed by TMDB.
        </p>
        <h2 className="section">Disclaimer</h2>
        <p>
          The service is provided “as is.” We are not liable for indirect or consequential damages arising from use of
          Marquee.
        </p>
        <h2 className="section">Contact</h2>
        <p>
          <a className="link" href="mailto:jprajapati2014@gmail.com">
            jprajapati2014@gmail.com
          </a>
        </p>
      </>
    ),
  },
};

export default function Legal({ kind }) {
  const page = copy[kind], { isAuthenticated } = useAuth();
  useTitle(page.title);
  return (
    <>
      <OpenTop room="" to={isAuthenticated ? '/home' : '/login'} action={isAuthenticated ? 'Your diary' : 'Sign in'} />
      <main id="main" className="page wrap column legal">
        <h1>{page.title}</h1>
        <p className="m c">Last updated {page.updated}</p>
        {page.body}
      </main>
      <Footer />
    </>
  );
}
