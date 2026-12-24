import { useEffect, useRef, useState } from 'react';
import { GoogleLogin, GoogleOAuthProvider } from '@react-oauth/google';
import { useTheme } from '../context/ThemeContext';

const clientId = import.meta.env.REACT_APP_GOOGLE_CLIENT_ID;
export const googleOn = Boolean(clientId);

/** Google draws its own button, so it needs telling how wide to be. Its script only loads where the button is. */
export default function GoogleButton({ onToken, onError, text = 'continue_with' }) {
  const ref = useRef();
  const [width, setWidth] = useState(0);
  const { theme } = useTheme();
  useEffect(() => {
    const size = new ResizeObserver(() => ref.current && setWidth(Math.min(400, Math.floor(ref.current.clientWidth))));
    size.observe(ref.current);
    return () => size.disconnect();
  }, []);
  return (
    // Its frame is light, whatever the page is.
    <div ref={ref} style={{ minHeight: 44, colorScheme: 'light' }}>
      {width > 0 && (
        <GoogleOAuthProvider clientId={clientId}>
          <GoogleLogin
            key={`${width}${theme}`} text={text} shape="pill" size="large" theme={theme === 'dark' ? 'filled_black' : 'outline'} width={String(width)}
            onSuccess={(r) => (r?.credential ? onToken(r.credential) : onError())} onError={onError}
          />
        </GoogleOAuthProvider>
      )}
    </div>
  );
}
