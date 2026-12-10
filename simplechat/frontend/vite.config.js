import { defineConfig } from 'vite';
import react from '@vitejs/plugin-react';

export default defineConfig({
  plugins: [react()],
  build: {
    // يرفع Terraform مجلد frontend/build عبر terraform/frontend_upload.tf.
    outDir: 'build',
    // يبلغ حجم حزمة JS نحو 800 كيلوبايت بسبب مكوّنات Amplify. إخفاء تحذير الحجم.
    chunkSizeWarningLimit: 1000,
  },
});
