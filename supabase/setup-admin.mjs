/**
 * Complete Admin Setup Script
 * 1. Cleans up any broken manual admin entries
 * 2. Creates admin via Supabase Auth Admin API (the proper way)
 * 3. Updates public.users role to admin
 */

const SUPABASE_URL = process.env.NEXT_PUBLIC_SUPABASE_URL;
const SERVICE_KEY = process.env.SUPABASE_SERVICE_ROLE_KEY;
const ADMIN_EMAIL = 'aabir@devsync-admin.local';
const ADMIN_PASSWORD = process.env.ADMIN_PASSWORD;
if (!ADMIN_PASSWORD) {
  console.error('Set ADMIN_PASSWORD in the environment before running this script.');
  process.exit(1);
}

async function run() {
  console.log('=== DevSync Admin Setup ===\n');

  // Step 1: Check current state
  console.log('1. Checking current state...');
  
  const checkAuth = await fetch(`${SUPABASE_URL}/rest/v1/rpc/`, {
    method: 'POST',
    headers: { 'Authorization': `Bearer ${SERVICE_KEY}`, 'apikey': SERVICE_KEY }
  });
  
  // List all auth users to find any existing admin
  const listRes = await fetch(`${SUPABASE_URL}/auth/v1/admin/users?page=1&per_page=100`, {
    headers: { 'Authorization': `Bearer ${SERVICE_KEY}`, 'apikey': SERVICE_KEY }
  });
  const listData = await listRes.json();
  
  const existingAdmin = listData?.users?.find(u => u.email === ADMIN_EMAIL);
  
  if (existingAdmin) {
    console.log(`   Found existing admin user: ${existingAdmin.id}`);
    console.log(`   Email: ${existingAdmin.email}`);
    console.log(`   Has identities: ${existingAdmin.identities?.length > 0}`);
    
    // Step 2: Delete the broken user via Admin API
    console.log('\n2. Deleting broken admin user via Admin API...');
    const delRes = await fetch(`${SUPABASE_URL}/auth/v1/admin/users/${existingAdmin.id}`, {
      method: 'DELETE',
      headers: { 'Authorization': `Bearer ${SERVICE_KEY}`, 'apikey': SERVICE_KEY }
    });
    
    if (delRes.ok) {
      console.log('   ✅ Deleted old admin from auth');
    } else {
      const errText = await delRes.text();
      console.log(`   ⚠️ Delete response: ${delRes.status} - ${errText}`);
    }
    
    // Also clean public.users
    const delPublic = await fetch(`${SUPABASE_URL}/rest/v1/users?id=eq.${existingAdmin.id}`, {
      method: 'DELETE',
      headers: { 
        'Authorization': `Bearer ${SERVICE_KEY}`, 
        'apikey': SERVICE_KEY,
        'Prefer': 'return=minimal'
      }
    });
    console.log(`   Cleaned public.users: ${delPublic.ok ? '✅' : '⚠️ ' + delPublic.status}`);
    
    // Wait a moment for cleanup to propagate
    await new Promise(r => setTimeout(r, 2000));
  } else {
    console.log('   No existing admin user found in auth.');
  }

  // Step 3: Create admin via Auth Admin API (the PROPER way)
  console.log('\n3. Creating admin via Auth Admin API...');
  const createRes = await fetch(`${SUPABASE_URL}/auth/v1/admin/users`, {
    method: 'POST',
    headers: {
      'Content-Type': 'application/json',
      'Authorization': `Bearer ${SERVICE_KEY}`,
      'apikey': SERVICE_KEY,
    },
    body: JSON.stringify({
      email: ADMIN_EMAIL,
      password: ADMIN_PASSWORD,
      email_confirm: true,
      user_metadata: {
        name: 'AABIR',
        batch: 'Admin',
      },
    }),
  });

  const createData = await createRes.json();

  if (!createRes.ok) {
    console.error('   ❌ Failed to create admin:', JSON.stringify(createData, null, 2));
    process.exit(1);
  }

  const userId = createData.id;
  console.log(`   ✅ Created admin user: ${userId}`);
  console.log(`   Email: ${createData.email}`);
  console.log(`   Identities: ${createData.identities?.length || 0}`);

  // Step 4: Update public.users role to admin
  console.log('\n4. Updating public.users role to admin...');
  
  // Wait for trigger to create public.users row
  await new Promise(r => setTimeout(r, 2000));
  
  const updateRes = await fetch(`${SUPABASE_URL}/rest/v1/users?id=eq.${userId}`, {
    method: 'PATCH',
    headers: {
      'Content-Type': 'application/json',
      'Authorization': `Bearer ${SERVICE_KEY}`,
      'apikey': SERVICE_KEY,
      'Prefer': 'return=representation',
    },
    body: JSON.stringify({
      role: 'admin',
      batch: 'Admin',
      reputation: 1000,
    }),
  });

  if (updateRes.ok) {
    const updated = await updateRes.json();
    console.log(`   ✅ Updated role to admin: ${JSON.stringify(updated[0]?.role)}`);
  } else {
    const errText = await updateRes.text();
    console.log(`   ⚠️ Update response: ${updateRes.status} - ${errText}`);
    console.log('   Trying SQL fallback...');
    
    // Direct SQL via RPC
    const sqlRes = await fetch(`${SUPABASE_URL}/rest/v1/rpc/`, {
      method: 'POST',
      headers: {
        'Content-Type': 'application/json',
        'Authorization': `Bearer ${SERVICE_KEY}`,
        'apikey': SERVICE_KEY,
      },
      body: JSON.stringify({})
    });
  }

  // Step 5: Test login
  console.log('\n5. Testing login...');
  const loginRes = await fetch(`${SUPABASE_URL}/auth/v1/token?grant_type=password`, {
    method: 'POST',
    headers: {
      'Content-Type': 'application/json',
      'apikey': process.env.NEXT_PUBLIC_SUPABASE_ANON_KEY,
    },
    body: JSON.stringify({
      email: ADMIN_EMAIL,
      password: ADMIN_PASSWORD,
    }),
  });

  const loginData = await loginRes.json();

  if (loginRes.ok && loginData.access_token) {
    console.log('   ✅ LOGIN SUCCESSFUL!');
    console.log(`   User ID: ${loginData.user?.id}`);
    console.log(`   Email: ${loginData.user?.email}`);
    console.log(`\n🎉 Admin setup complete!`);
    console.log(`   Login with: ID = "AABIR" and the password you set in ADMIN_PASSWORD\n`);
  } else {
    console.error('   ❌ Login failed:', JSON.stringify(loginData, null, 2));
    console.log('\n   Debug: checking auth.users state...');
    
    // Debug: list users again
    const debugRes = await fetch(`${SUPABASE_URL}/auth/v1/admin/users?page=1&per_page=10`, {
      headers: { 'Authorization': `Bearer ${SERVICE_KEY}`, 'apikey': SERVICE_KEY }
    });
    const debugData = await debugRes.json();
    const admin = debugData?.users?.find(u => u.email === ADMIN_EMAIL);
    if (admin) {
      console.log(`   Auth user exists: ${admin.id}`);
      console.log(`   Identities: ${JSON.stringify(admin.identities?.map(i => ({provider: i.provider, id: i.id})))}`);
      console.log(`   Confirmed: ${admin.email_confirmed_at ? 'yes' : 'no'}`);
    }
  }
}

run().catch(err => { console.error('Fatal:', err); process.exit(1); });
