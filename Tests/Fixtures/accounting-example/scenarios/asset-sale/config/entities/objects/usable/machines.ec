// The four sales in the depreciation example of the Belastingdienst; see README.md.
entity {
    use alias demo_machines

    unit gain_early {
        details { Machine in use from 2018, sold in January 2026 for 11500.00. }
        metadata { asset_category = other_tangible_fixed_assets }
        profile {
            acquisition {
                date { year = 2018; month = 1; day = 1 }
                entry = 9970
                account = BMvaBeiVvpIna
                valuation { acquisition_cost { direct = 30000.00; indirect = 0.00 } }
            }
            commission_date { year = 2018; month = 1; day = 1 }
            disposal {
                date { year = 2026; month = 1; day = 20 }
                entry = 9980
                account = BMvaBeiVvpDes
                contra = BMvaBeiCaeDca
                result = WAfsRvmBei
            }
        }
        depreciation {
            method = straight_line
            useful_life_years = 10
            residual_value { amount = 5000.00 }
            account = WAfsAmvBei
            contra = BMvaBeiCaeAfs
        }
    }

    unit loss_early {
        details { Machine in use from 2018, sold in January 2026 for 7500.00. }
        metadata { asset_category = other_tangible_fixed_assets }
        profile {
            acquisition {
                date { year = 2018; month = 1; day = 1 }
                entry = 9971
                account = BMvaBeiVvpIna
                valuation { acquisition_cost { direct = 30000.00; indirect = 0.00 } }
            }
            commission_date { year = 2018; month = 1; day = 1 }
            disposal {
                date { year = 2026; month = 1; day = 20 }
                entry = 9981
                account = BMvaBeiVvpDes
                contra = BMvaBeiCaeDca
                result = WAfsRvmBei
            }
        }
        depreciation {
            method = straight_line
            useful_life_years = 10
            residual_value { amount = 5000.00 }
            account = WAfsAmvBei
            contra = BMvaBeiCaeAfs
        }
    }

    unit gain_late {
        details { Machine in use from 2014, sold in January 2026 for 7000.00. }
        metadata { asset_category = other_tangible_fixed_assets }
        profile {
            acquisition {
                date { year = 2014; month = 1; day = 1 }
                entry = 9972
                account = BMvaBeiVvpIna
                valuation { acquisition_cost { direct = 30000.00; indirect = 0.00 } }
            }
            commission_date { year = 2014; month = 1; day = 1 }
            disposal {
                date { year = 2026; month = 1; day = 20 }
                entry = 9982
                account = BMvaBeiVvpDes
                contra = BMvaBeiCaeDca
                result = WAfsRvmBei
            }
        }
        depreciation {
            method = straight_line
            useful_life_years = 10
            residual_value { amount = 5000.00 }
            account = WAfsAmvBei
            contra = BMvaBeiCaeAfs
        }
    }

    unit loss_late {
        details { Machine in use from 2014, sold in January 2026 for 3500.00. }
        metadata { asset_category = other_tangible_fixed_assets }
        profile {
            acquisition {
                date { year = 2014; month = 1; day = 1 }
                entry = 9973
                account = BMvaBeiVvpIna
                valuation { acquisition_cost { direct = 30000.00; indirect = 0.00 } }
            }
            commission_date { year = 2014; month = 1; day = 1 }
            disposal {
                date { year = 2026; month = 1; day = 20 }
                entry = 9983
                account = BMvaBeiVvpDes
                contra = BMvaBeiCaeDca
                result = WAfsRvmBei
            }
        }
        depreciation {
            method = straight_line
            useful_life_years = 10
            residual_value { amount = 5000.00 }
            account = WAfsAmvBei
            contra = BMvaBeiCaeAfs
        }
    }
}
