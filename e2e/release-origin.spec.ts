import { expect, test } from '@playwright/test';

test('the Country production bundle checks authentication on its own origin', async ({ page }) => {
  await page.route('**/api/v1/auth/me', route => route.fulfill({
    status: 401,
    json: { error: { code: 'UNAUTHENTICATED', message: 'Sign in to continue.' } },
  }));
  const authenticationRequest = page.waitForRequest(request => new URL(request.url()).pathname === '/api/v1/auth/me');
  await page.goto('/');
  const request = await authenticationRequest;
  expect(new URL(request.url()).origin).toBe(new URL(page.url()).origin);
  await expect(page.getByRole('heading', { name: 'Sign in to Mazao' })).toBeVisible();
});
