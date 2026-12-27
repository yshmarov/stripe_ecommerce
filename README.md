# Minimal Stripe ecommerce store

The Stripe Checkout (Shopping Cart) app allows you to accept payments for multiple products at once. You can also include shipping charges, tax and promo codes.

### Customer-facing:

Core features:

- ✅ SEO-friendly product directory with search
- ✅ Add to cart
- ✅ Order summary
- ✅ Payment processing
- ✅ Order history
- ✅ No login flow (cookie = authentication)

Bonus features:

- ✅ i18n 🇬🇧🌍
- ✅ Order queue (private or public)
- ✅ Review (1 or 5 stars)
- ⏳ Log in with Google

### Admin:

- ✅ General store settings
- ✅ Order fulfillment
- ✅ Stats

## Optional InPost locker pickup in Poland

Run `bin/rails db:migrate` and include `PL` in the store's shipping countries.
Set both environment variables and restart the app.

- `INPOST_GEOWIDGET_TOKEN` is the public [GeoWidget token](https://geowidget.inpost.pl/docs/) for the storefront domain. The browser receives this value. Never put a ShipX API key here.
- `INPOST_SHIPPING_RATE_ID` is a dedicated active Stripe shipping rate (`shr_…`) in the order currency. Reserve this rate for pickup. Set its amount to zero for free pickup. Keep home rates separate.

Open a draft order and choose InPost. The map loads on demand. Select a point, check the displayed code and address, then continue to Stripe Checkout. The store validates the submitted fields and rate. It does not reserve the locker or check its live availability with ShipX.

For a manual check, use a domain covered by the token and Stripe test mode. Change the point and verify only the pickup rate appears in Checkout. Cancel, switch to home delivery and verify Stripe requests the home address and excludes the pickup rate. Complete a pickup payment in test mode and compare the point in the customer's order, the admin view and the order notification.

## Usecases

- McDonalds-like self-service (restaurant)
- Online bookstore

### Deploy to production

ENV VARS (Heroku example):

```sh
heroku config:set RAILS_MASTER_KEY=`cat config/master.key`
heroku config:set STRIPE_WEBHOOK_SECRET='whsec_foo'
heroku config:set STRIPE_SECRET_KEY='sk_foo'
heroku config:set ADMIN_USERNAME='admin'
heroku config:set ADMIN_PASSWORD='password'
heroku config:set HONEYBADGER_API_KEY='hbp_foo'
```

[Create a stripe webhook endpoint](https://dashboard.stripe.com/webhooks/create?events=product.created%2Cproduct.deleted%2Cproduct.updated%2Cprice.created%2Cprice.deleted%2Cprice.updated%2Ccheckout.session.completed%2Caccount.updated)

[One-click Heroku deploy](https://dashboard.heroku.com/new?template=https://github.com/yshmarov/superails)
