Id targetAccountId = '001ak00004URY4VAAX';

// 1. Clean up the existing Alaris Product2.Description from the earlier CSV import
List<Product2> existingAlaris = [
    SELECT Id, Description
    FROM Product2
    WHERE Id = '01tak00000ZM3CnAAL'
    LIMIT 1
];
if (!existingAlaris.isEmpty()) {
    existingAlaris[0].Description = 'CareFusion / BD — Model 8100 programmable intravenous infusion pump module';
    update existingAlaris;
}

// 2. Define the 8 prototype Product2 records (3 initial device + 5 expanded drug/device)
List<Product2> products = new List<Product2>{
    new Product2(
        Name = 'BIOFIRE Blood Culture Identification 2 (BCID2) Panel',
        ProductCode = 'RFIT-ASY-0147',
        StockKeepingUnit = 'SKU-BCID2-0147',
        Family = 'Microbiology Diagnostics',
        IsActive = true,
        Description = 'BioFire Diagnostics, LLC — 30 pack panel; false-negative bacterial/yeast/AMR risk (Recall Z-0583-2027)'
    ),
    new Product2(
        Name = 'Beaver Mini-Blade',
        ProductCode = 'BEAVER6400',
        StockKeepingUnit = 'SKU-BV-6400',
        Family = 'Ophthalmic Instruments',
        IsActive = true,
        Description = 'Beaver-Visitec International, Inc. — rounded tip sharp on one side; open-seal sterility risk (Recall Z-0584-2027)'
    ),
    new Product2(
        Name = 'Aerogen CNTS 60 mL Syringe Pouched Nebulizer',
        ProductCode = 'AG-AS3085',
        StockKeepingUnit = 'SKU-NEB-AG3085',
        Family = 'Respiratory Therapy',
        IsActive = true,
        Description = 'Aerogen Ltd. — pack of 5 direct patient interface nebulizers; potential mispacked ENFit enteral syringe (Recall Z-0593-2027)'
    ),
    new Product2(
        Name = '0.9% Sodium Chloride Injection, USP (100 mL)',
        ProductCode = '0990-7984-23',
        StockKeepingUnit = 'SKU-IV-0990-7984',
        Family = 'IV Fluids & Electrolytes',
        IsActive = true,
        Description = 'Otsuka ICU Medical LLC — 100 mL single-dose container; Class I overwrap mix-up risk with Potassium Chloride 10 mEq (Recall D-0001-2027)'
    ),
    new Product2(
        Name = 'Dexmedetomidine HCl in 0.9% Sodium Chloride Injection (400 mcg/100 mL)',
        ProductCode = '42023-187-10',
        StockKeepingUnit = 'SKU-RX-42023-187',
        Family = 'Inpatient Pharmacy - Sedatives',
        IsActive = true,
        Description = 'Par Health USA, LLC — 10x100 mL single-dose vials; Class I cellulose/stopper particulate risk (Recall D-0072-2027)'
    ),
    new Product2(
        Name = 'Vancomycin Hydrochloride for Injection, USP (1.25 g)',
        ProductCode = '55150-471-10',
        StockKeepingUnit = 'SKU-RX-55150-471',
        Family = 'Inpatient Pharmacy - Anti-Infectives',
        IsActive = true,
        Description = 'Eugia US LLC — 30 mL single-dose vials (10-pack); Class I glass particulate contamination (Recall D-0200-2027)'
    ),
    new Product2(
        Name = 'HemosIL AcuStar HIT-IgG(PF-4)',
        ProductCode = '0009800127',
        StockKeepingUnit = 'SKU-LAB-0009800127',
        Family = 'Coagulation & Hematology Diagnostics',
        IsActive = true,
        Description = 'Instrumentation Laboratory — in vitro diagnostic; calibration or up to 47% negative bias risk on HIT samples (Recall Z-0001-2027)'
    ),
    new Product2(
        Name = 'Expressaire Disposable Tourniquet Cuff 30" x 4" 1-Line',
        ProductCode = '553322',
        StockKeepingUnit = 'SKU-OR-553322',
        Family = 'Surgical & OR Supplies',
        IsActive = true,
        Description = 'ASP Global, LLC — sterile single-use tourniquet cuff; 10-year vs. 5-year shelf-life validation discrepancy (Recall Z-0003-2027)'
    )
};
insert products;

// 3. Insert the 8 linked Asset records (plus 1 non-recalled decoy lot for Dexmedetomidine)
List<Asset> assets = new List<Asset>{
    new Asset(
        Name = 'Microbiology BCID2 Panel Pack #01',
        AccountId = targetAccountId,
        Product2Id = products[0].Id,
        SerialNumber = '0727226',
        Status = 'Purchased',
        Quantity = 1,
        Description = 'Lot 0727226, UDI-DI 00815381020338, Core Lab'
    ),
    new Asset(
        Name = 'OR Ophthalmic Blade Stock #02',
        AccountId = targetAccountId,
        Product2Id = products[1].Id,
        SerialNumber = '6097789',
        Status = 'Purchased',
        Quantity = 1,
        Description = 'Lot 6097789, GTIN 00886158004394, Surgery Supply'
    ),
    new Asset(
        Name = 'Respiratory CNTS Pack #03',
        AccountId = targetAccountId,
        Product2Id = products[2].Id,
        SerialNumber = '26F10013',
        Status = 'Installed',
        Quantity = 5,
        Description = 'Vendor lot 26F10013, mapped syringe lot HM26031, UDI-DI 05391517930405, Respiratory Care'
    ),
    new Asset(
        Name = 'ICU Saline Bag Stock #01',
        AccountId = targetAccountId,
        Product2Id = products[3].Id,
        SerialNumber = '1042188',
        Status = 'Purchased',
        Quantity = 10,
        Description = 'Lot 1042188, Exp 10/31/2027, NDC 0990-7984-23, Main ICU Medication Room'
    ),
    new Asset(
        Name = 'Pharmacy Dexmedetomidine Carton #02',
        AccountId = targetAccountId,
        Product2Id = products[4].Id,
        SerialNumber = '87558',
        Status = 'Purchased',
        Quantity = 4,
        Description = 'Lot 87558, Exp 02/28/2027, Vial NDC 42023-187-01, Central Pharmacy'
    ),
    new Asset(
        Name = 'Pharmacy Dexmedetomidine Carton #03 (Unaffected Lot)',
        AccountId = targetAccountId,
        Product2Id = products[4].Id,
        SerialNumber = '87559',
        Status = 'Purchased',
        Quantity = 6,
        Description = 'Lot 87559, Exp 05/31/2027, Vial NDC 42023-187-01, Central Pharmacy'
    ),
    new Asset(
        Name = 'Pharmacy Vancomycin Vial Pack #03',
        AccountId = targetAccountId,
        Product2Id = products[5].Id,
        SerialNumber = '3VM26026A',
        Status = 'Purchased',
        Quantity = 6,
        Description = 'Lot 3VM26026A, Exp 7/31/2028, Vial NDC 55150-471-01, Inpatient Pharmacy'
    ),
    new Asset(
        Name = 'Core Lab HIT-IgG Reagent Kit #04',
        AccountId = targetAccountId,
        Product2Id = products[6].Id,
        SerialNumber = 'B40005',
        Status = 'Installed',
        Quantity = 2,
        Description = 'Lot B40005, Exp 01/16/2027, UDI-DI 08426951126545, Core Hematology Lab'
    ),
    new Asset(
        Name = 'OR Tourniquet Cuff Box #05',
        AccountId = targetAccountId,
        Product2Id = products[7].Id,
        SerialNumber = 'S0922STY',
        Status = 'Purchased',
        Quantity = 3,
        Description = 'Lot S0922STY, UDI-DI 00885914010532, Surgery Prep'
    )
};
insert assets;

System.debug('Seeded ' + products.size() + ' Product2 and ' + assets.size() + ' Asset records.');