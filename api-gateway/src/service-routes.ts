export const SERVICE_ROUTES = {
  posts: {
    prefix: '/posts',
    urlConfigKey: 'POST_SERVICE_URL',
  },
  auth: {
    prefix: '/auth',
    urlConfigKey: 'AUTH_SERVICE_URL',
  },
  notifications: {
    prefix: '/notifications',
    urlConfigKey: 'NOTIFICATION_SERVICE_URL',
  },
  users: {
    // Includes raw PUT/DELETE /users/me/media/avatar|cover; image GETs use the media origin.
    prefix: '/users',
    urlConfigKey: 'USER_SERVICE_URL',
  },
  ai: {
    prefix: '/ai',
    urlConfigKey: 'AI_SERVICE_URL',
  },
  chat: {
    prefix: '/chat',
    urlConfigKey: 'CHAT_SERVICE_URL',
  },
  // Includes /admin/comment-reviews and versioned moderation decisions.
  admin: {
    prefix: '/admin',
    urlConfigKey: 'ADMIN_SERVICE_URL',
  },
  // Checkout, current order, PayOS callback and browser return pages.
  payments: {
    prefix: '/payments',
    urlConfigKey: 'PAYMENT_SERVICE_URL',
  },
  // Purchasable plans and the authenticated account's subscription.
  subscriptions: {
    prefix: '/subscriptions',
    urlConfigKey: 'PAYMENT_SERVICE_URL',
  },
  moments: {
    prefix: '/moments',
    urlConfigKey: 'POST_SERVICE_URL',
  },
} as const;

export type ServiceName = keyof typeof SERVICE_ROUTES;
