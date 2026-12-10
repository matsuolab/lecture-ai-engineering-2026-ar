// frontend/src/App.jsx
import React, { useState, useEffect, useRef } from 'react';
import { Amplify } from 'aws-amplify';
import { fetchAuthSession } from 'aws-amplify/auth';
import { Authenticator } from '@aws-amplify/ui-react';
import '@aws-amplify/ui-react/styles.css';
import axios from 'axios';
import './App.css';

// تحميل الإعدادات.
const loadConfig = () => {
  // قراءة الإعدادات من الكائن window.
  if (window.REACT_APP_CONFIG) {
    return {
      apiEndpoint: window.REACT_APP_CONFIG.apiEndpoint,
      userPoolId: window.REACT_APP_CONFIG.userPoolId,
      userPoolClientId: window.REACT_APP_CONFIG.userPoolClientId,
      region: window.REACT_APP_CONFIG.region,
    };
  }

  // للتطوير المحلي، اضبط متغيرات VITE_ في frontend/.env.local.
  return {
    apiEndpoint: import.meta.env.VITE_API_ENDPOINT || 'YOUR_API_ENDPOINT',
    userPoolId: import.meta.env.VITE_USER_POOL_ID || 'YOUR_USER_POOL_ID',
    userPoolClientId: import.meta.env.VITE_USER_POOL_CLIENT_ID || 'YOUR_USER_POOL_CLIENT_ID',
    region: import.meta.env.VITE_REGION || 'us-east-1',
  };
};

// الحصول على الإعدادات.
const config = loadConfig();

// إعداد Amplify. تتضمن قيمة userPoolId المنطقة.
Amplify.configure({
  Auth: {
    Cognito: {
      userPoolId: config.userPoolId,
      userPoolClientId: config.userPoolClientId,
      loginWith: { email: true },
    },
  },
});

// تعريف مكوّن ChatInterface.
function ChatInterface({ signOut, user }) {
  const [messages, setMessages] = useState([]);
  const [input, setInput] = useState('');
  const [loading, setLoading] = useState(false);
  const [error, setError] = useState(null);
  const messagesEndRef = useRef(null);

  // التمرير تلقائيًا عند إضافة رسائل.
  useEffect(() => {
    scrollToBottom();
  }, [messages]);

  const scrollToBottom = () => {
    messagesEndRef.current?.scrollIntoView({ behavior: 'smooth' });
  };

  // إرسال رسالة دردشة.
  const handleSubmit = async (e) => {
    e.preventDefault();
    if (!input.trim()) return;

    const userMessage = input;
    setInput('');
    setMessages(prev => [...prev, { role: 'user', content: userMessage }]);
    setLoading(true);
    setError(null);

    try {
      // الحصول على رمز المصادقة.
      const { tokens } = await fetchAuthSession();
      const idToken = tokens?.idToken?.toString();
      if (!idToken) {
        throw new Error('انتهت صلاحية الجلسة. سجّل الدخول مجددًا.');
      }

      const response = await axios.post(config.apiEndpoint, {
        message: userMessage,
        conversationHistory: messages
      }, {
        headers: {
          'Authorization': idToken,
          'Content-Type': 'application/json'
        }
      });

      if (response.data.success) {
        setMessages(prev => [...prev, { role: 'assistant', content: response.data.response }]);
      } else {
        setError('تعذّر الحصول على الرد');
      }
    } catch (err) {
      console.error("API Error:", err);
      setError(`حدث خطأ: ${err.message}`);
    } finally {
      setLoading(false);
    }
  };

  // مسح المحادثة
  const clearConversation = () => {
    setMessages([]);
  };

  return (
    <div className="App">
      <header className="App-header">
        <h1>محادثة Bedrock</h1>
        <div className="header-buttons">
          <button className="clear-button" onClick={clearConversation}>
            مسح المحادثة
          </button>
          <button className="logout-button" onClick={signOut}>
            تسجيل الخروج ({user?.signInDetails?.loginId ?? user?.username})
          </button>
        </div>
      </header>

      <main className="chat-container">
        <div className="messages-container">
          {messages.length === 0 ? (
            <div className="welcome-message">
              <h2>مرحبًا بك في محادثة Bedrock</h2>
              <p>اطرح سؤالًا للبدء.</p>
            </div>
          ) : (
            messages.map((msg, index) => (
              <div key={index} className={`message ${msg.role}`}>
                <div className="message-content">
                  {msg.content.split('\n').map((line, i) => (
                    <p key={i}>{line}</p>
                  ))}
                </div>
              </div>
            ))
          )}

          {loading && (
            <div className="message assistant loading">
              <div className="typing-indicator">
                <span></span>
                <span></span>
                <span></span>
              </div>
            </div>
          )}

          {error && (
            <div className="error-message">
              {error}
            </div>
          )}

          <div ref={messagesEndRef} />
        </div>

        <form onSubmit={handleSubmit} className="input-form">
          <textarea
            value={input}
            onChange={(e) => setInput(e.target.value)}
            placeholder="اكتب رسالة…"
            disabled={loading}
            onKeyDown={(e) => {
              if (e.key === 'Enter' && !e.shiftKey) {
                e.preventDefault();
                handleSubmit(e);
              }
            }}
          />
          <button type="submit" disabled={loading || !input.trim()}>
            إرسال
          </button>
        </form>
      </main>

      <footer>
        <p>Powered by Amazon Bedrock</p>
      </footer>
    </div>
  );
}

function App() {
  return (
    // إخفاء تبويب Create Account لأن Cognito يعطّل التسجيل الذاتي.
    // يمكن تسجيل الدخول فقط بالعناوين المدرجة ضمن allowed_emails في terraform.tfvars.
    <Authenticator hideSignUp>
      {({ signOut, user }) => (
        <ChatInterface signOut={signOut} user={user} />
      )}
    </Authenticator>
  );
}

export default App;
