import { makeSyntheticGtin14 } from './gs1.js';

export const GROUP_CATEGORIES = {
  Group1: ['standard', 'herhaal'],
  Group2: ['standard', 'herhaal'],
  Group3: ['d2p'],
  Group4: ['schotpoort'],
  Group5: ['red', 'black', 'blanco'],
};

export const GROUPS = Object.keys(GROUP_CATEGORIES);

export const DEMO_EMPLOYEES = [
  { code: 'EMP-001', name: 'M. Chen', role: 'Senior Picker' },
  { code: 'EMP-002', name: 'A. Jansen', role: 'Order Picker' },
  { code: 'EMP-003', name: 'S. Bakker', role: 'Cold-Chain Picker' },
];

/**
 * 20 realistic pharmacy medicines across Ambient (Zone 1.x) and Cold-Chain (Zone 2.x).
 * Includes:
 * - 1 EXPIRED demo pack (id 14: Amoxicillin 500mg — expiry 2025-10-31) for expiry rejection testing
 * - 2 low-stock items (qty 4 and qty 7) so Stock Tracking highlights alerts immediately
 */
export const DEMO_PRODUCTS = [
  // Ambient (Zone 1.1 & 1.2)
  { id: 1, sku: 'PHL-1001', name: 'Paracetamol 500mg Tablets', unit: 'box (30)', batchLot: 'LOT-2701-A', expiryDate: '2028-06-30', cold: false, loc: '1.1.1.1', stock: 50 },
  { id: 2, sku: 'PHL-1002', name: 'Ibuprofen 400mg Coated', unit: 'box (20)', batchLot: 'LOT-2702-B', expiryDate: '2028-03-31', cold: false, loc: '1.1.1.2', stock: 42 },
  { id: 3, sku: 'PHL-1003', name: 'Omeprazole 20mg Capsules', unit: 'box (28)', batchLot: 'LOT-2703-A', expiryDate: '2027-11-30', cold: false, loc: '1.1.2.1', stock: 38 },
  { id: 4, sku: 'PHL-1004', name: 'Metformin 850mg Tablets', unit: 'box (60)', batchLot: 'LOT-2704-C', expiryDate: '2028-09-30', cold: false, loc: '1.1.2.2', stock: 45 },
  { id: 5, sku: 'PHL-1005', name: 'Atorvastatin 20mg Tablets', unit: 'box (30)', batchLot: 'LOT-2705-A', expiryDate: '2028-01-31', cold: false, loc: '1.1.3.1', stock: 48 },
  { id: 6, sku: 'PHL-1006', name: 'Lisinopril 10mg Tablets', unit: 'box (30)', batchLot: 'LOT-2706-D', expiryDate: '2027-12-31', cold: false, loc: '1.1.3.2', stock: 7 },
  { id: 7, sku: 'PHL-1007', name: 'Cetirizine 10mg Antihistamine', unit: 'box (30)', batchLot: 'LOT-2707-A', expiryDate: '2028-08-31', cold: false, loc: '1.1.4.1', stock: 50 },
  { id: 8, sku: 'PHL-1008', name: 'Salbutamol 100mcg Inhaler', unit: 'inhaler', batchLot: 'LOT-2708-B', expiryDate: '2027-10-31', cold: false, loc: '1.1.4.2', stock: 31 },
  { id: 9, sku: 'PHL-1009', name: 'Levothyroxine 50mcg Tablets', unit: 'box (90)', batchLot: 'LOT-2709-A', expiryDate: '2028-05-31', cold: false, loc: '1.2.1.1', stock: 44 },
  { id: 10, sku: 'PHL-1010', name: 'Amlodipine 5mg Tablets', unit: 'box (30)', batchLot: 'LOT-2710-C', expiryDate: '2028-04-30', cold: false, loc: '1.2.1.2', stock: 36 },
  { id: 11, sku: 'PHL-1011', name: 'Azithromycin 250mg Pack', unit: 'box (6)', batchLot: 'LOT-2711-A', expiryDate: '2027-09-30', cold: false, loc: '1.2.2.1', stock: 29 },
  { id: 12, sku: 'PHL-1012', name: 'Vitamin D3 2000IU Softgels', unit: 'bottle (60)', batchLot: 'LOT-2712-B', expiryDate: '2028-11-30', cold: false, loc: '1.2.2.2', stock: 50 },
  { id: 13, sku: 'PHL-1013', name: 'Pantoprazole 40mg Gastro', unit: 'box (30)', batchLot: 'LOT-2713-A', expiryDate: '2028-02-29', cold: false, loc: '1.2.3.1', stock: 4 },
  { id: 14, sku: 'PHL-1014', name: 'Amoxicillin 500mg (EXPIRED DEMO)', unit: 'box (21)', batchLot: 'LOT-2409-EXP', expiryDate: '2025-10-31', cold: false, loc: '1.2.3.2', stock: 18 },

  // Cold Chain (Zone 2.1 Fridge)
  { id: 15, sku: 'PHL-2001', name: 'Insulin Glargine 100U/mL Pen', unit: 'pack (5 pens)', batchLot: 'COLD-2701-A', expiryDate: '2027-08-31', cold: true, loc: '2.1.1.1', stock: 34 },
  { id: 16, sku: 'PHL-2002', name: 'Insulin Aspart RapidFlex', unit: 'pack (5 pens)', batchLot: 'COLD-2702-B', expiryDate: '2027-07-31', cold: true, loc: '2.1.1.2', stock: 26 },
  { id: 17, sku: 'PHL-2003', name: 'Adalimumab 40mg Pre-Filled', unit: 'pack (2 syr)', batchLot: 'COLD-2703-A', expiryDate: '2027-12-31', cold: true, loc: '2.1.2.1', stock: 19 },
  { id: 18, sku: 'PHL-2004', name: 'Influenza Quad Vaccine', unit: 'vial (10x)', batchLot: 'COLD-2704-C', expiryDate: '2027-06-30', cold: true, loc: '2.1.2.2', stock: 6 },
  { id: 19, sku: 'PHL-2005', name: 'Semaglutide 1mg Injector', unit: 'pen', batchLot: 'COLD-2705-A', expiryDate: '2028-01-31', cold: true, loc: '2.1.3.1', stock: 24 },
  { id: 20, sku: 'PHL-2006', name: 'Latanoprost 50mcg Eye Drops', unit: 'bottle (2.5mL)', batchLot: 'COLD-2706-B', expiryDate: '2027-09-30', cold: true, loc: '2.1.3.2', stock: 40 },
].map((p) => ({
  ...p,
  gtin: makeSyntheticGtin14(p.id),
}));

export const DEMO_PACKING_BINS = Array.from({ length: 20 }, (_, idx) => {
  const num = String(idx + 1).padStart(3, '0');
  return { qrCode: `PCK-BIN-${num}`, label: `Packing Bin ${num}` };
});
