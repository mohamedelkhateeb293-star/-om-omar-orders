
const cfg = window.APP_CONFIG || {};
const ready = window.supabase && cfg.SUPABASE_URL?.startsWith("https://") && !cfg.SUPABASE_URL.includes("ضع_");
const db = ready ? window.supabase.createClient(cfg.SUPABASE_URL, cfg.SUPABASE_ANON_KEY) : null;

let products = [];
let areas = [];
let settings = { whatsapp_number: cfg.DEMO_WHATSAPP || "201032171350" };
let cart = {};

const $ = id => document.getElementById(id);
const money = n => `${Number(n || 0).toFixed(2).replace(/\.00$/, "")} ج.م`;

function notice(t) {
  $("status").textContent = t;
}

async function load() {
  if (!db) {
    products = [
      { id: "d1", name: "وجبة بيتية (مثال)", description: "استبدل بيانات المثال من لوحة الإدارة", price: 100, available: true },
      { id: "d2", name: "صنف تجريبي آخر", description: "يمكنك حذف هذا الصنف", price: 75, available: true }
    ];
    areas = [{ id: "a1", name: "داخل المنطقة (مثال)", fee: 15 }];
    notice("نسخة معاينة: اربط Supabase لتفعيل المزامنة والطلبات أونلاين.");
  } else {
    const [p, a, s] = await Promise.all([
      db.from("products").select("*").eq("available", true).order("name"),
      db.from("delivery_areas").select("*").eq("active", true).order("name"),
      db.from("settings").select("*").eq("id", 1).maybeSingle()
    ]);

    if (p.error || a.error || s.error) {
      notice("تعذر تحميل البيانات. راجع إعداد قاعدة البيانات.");
      console.error("Load error:", p.error || a.error || s.error);
      return;
    }

    products = p.data || [];
    areas = a.data || [];
    settings = s.data || settings;
    notice("اختار الأصناف وأضفها إلى طلبك.");
  }

  render();
}

function render() {
  $("menu").innerHTML = products.map(p => `
    <article class="item">
      <h3>${esc(p.name)}</h3>
      <p>${esc(p.description || "")}</p>
      <div class="price">${money(p.price)}</div>
      <div class="qty">
        <button data-minus="${p.id}">−</button>
        <input aria-label="الكمية" id="q-${p.id}" type="number" min="0" value="${cart[p.id] || 0}">
        <button data-plus="${p.id}">+</button>
      </div>
    </article>
  `).join("") || "<p>لا توجد أصناف متاحة حاليًا.</p>";

  $("area").innerHTML =
    '<option value="">اختار المنطقة</option>' +
    areas.map(a => `<option value="${a.id}">${esc(a.name)} — ${money(a.fee)}</option>`).join("");

  document.querySelectorAll("[data-plus]").forEach(b => {
    b.onclick = () => setQty(b.dataset.plus, (cart[b.dataset.plus] || 0) + 1);
  });

  document.querySelectorAll("[data-minus]").forEach(b => {
    b.onclick = () => setQty(b.dataset.minus, Math.max(0, (cart[b.dataset.minus] || 0) - 1));
  });

  products.forEach(p => {
    const el = $("q-" + p.id);
    el.onchange = () => setQty(p.id, Math.max(0, Number(el.value) || 0));
  });

  $("fulfillment").onchange = () => {
    $("areaWrap").hidden = $("addressWrap").hidden = $("fulfillment").value === "pickup";
    calc();
  };

  $("area").onchange = calc;
  calc();
}

function setQty(id, n) {
  cart[id] = n;
  if (!n) delete cart[id];

  const el = $("q-" + id);
  if (el) el.value = n;

  calc();
}

function calc() {
  const sub = products.reduce((s, p) => s + (cart[p.id] || 0) * Number(p.price), 0);
  let fee = 0;

  if ($("fulfillment").value === "delivery") {
    const a = areas.find(x => x.id === $("area").value);
    fee = Number(a?.fee || 0);
  }

  $("subtotal").textContent = money(sub);
  $("deliveryFee").textContent = money(fee);
  $("total").textContent = money(sub + fee);

  return { sub, fee, total: sub + fee };
}

function esc(s) {
  return String(s ?? "").replace(/[&<>"']/g, c => ({
    "&": "&amp;",
    "<": "&lt;",
    ">": "&gt;",
    '"': "&quot;",
    "'": "&#39;"
  }[c]));
}

$("sendOrder").onclick = async () => {
  const chosen = products.filter(p => cart[p.id] > 0);

  if (!chosen.length) return alert("اختار صنفًا واحدًا على الأقل.");

  const name = $("customerName").value.trim();
  const phone = $("phone").value.trim();
  const mode = $("fulfillment").value;
  const area = areas.find(a => a.id === $("area").value);
  const address = $("address").value.trim();

  if (!name || !phone) return alert("اكتب الاسم ورقم الموبايل.");

  if (mode === "delivery" && (!area || !address)) {
    return alert("اختار منطقة التوصيل واكتب العنوان بالتفصيل.");
  }

  const totals = calc();

  const items = chosen.map(p => ({
    product_id: p.id,
    name: p.name,
    quantity: cart[p.id],
    unit_price: Number(p.price),
    line_total: cart[p.id] * Number(p.price)
  }));

  const order = {
    customer_name: name,
    customer_phone: phone,
    second_phone: $("phone2").value.trim() || null,
    delivery_area_id: mode === "delivery" ? area.id : null,
    order_type: mode,
    payment_method: "cash",
    fulfillment: mode,
    area_name: mode === "delivery" ? area.name : null,
    address: mode === "delivery" ? address : null,
    notes: $("notes").value.trim() || null,
    items,
    subtotal: totals.sub,
    delivery_fee: mode === "delivery" ? totals.fee : 0,
    total: totals.total,
    status: "new"
  };

  if (db) {
    const { error } = await db.from("orders").insert(order);

    if (error) {
      console.error("Order error:", error);
      alert("لم يتم تسجيل الطلب: " + error.message);
      return;
    }
  }

  const lines = items.map(i =>
    `• ${i.name} × ${i.quantity} = ${money(i.line_total)}`
  ).join("\n");

  const msg = `طلب جديد — أم عمر
الاسم: ${name}
الموبايل: ${phone}
رقم بديل: ${order.second_phone || "—"}
الاستلام: ${mode === "delivery" ? "دليفري" : "استلام"}
${mode === "delivery" ? `المنطقة: ${area.name}
العنوان: ${address}
` : ""}
الأصناف:
${lines}
قيمة الأصناف: ${money(totals.sub)}
التوصيل: ${money(order.delivery_fee)}
الإجمالي: ${money(totals.total)}
ملاحظات: ${order.notes || "—"}`;

  const wa = String(settings.whatsapp_number || cfg.DEMO_WHATSAPP || "201032171350").replace(/\D/g, "");

  window.open(`https://wa.me/${wa}?text=${encodeURIComponent(msg)}`, "_blank");

  alert("تم تجهيز الطلب. اضغط إرسال داخل واتساب لإرساله للمطعم.");
};

load();
