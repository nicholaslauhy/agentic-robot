import SwiftUI

struct NP299Choice: Identifiable {
    let label: String
    var searchTerms = ""

    var id: String { label }

    func matches(_ query: String) -> Bool {
        query.isEmpty || label.localizedStandardContains(query) || searchTerms.localizedStandardContains(query)
    }
}

enum NP299Choices {
    private static let english = Locale(identifier: "en_SG")

    static let nationalities: [NP299Choice] = {
        // Citizen names from the FCDO Geographical Names Index, with common variants.
        // https://www.gov.uk/csv-preview/6a5e0ceb9e2827ee5f6d08ca/FCDO_Geographical_Names_Index_July2026.csv
        let citizenNames = [
            "AD": "Andorran", "AE": "Emirati", "AF": "Afghan", "AG": "Citizen of Antigua and Barbuda",
            "AL": "Albanian", "AM": "Armenian", "AO": "Angolan", "AR": "Argentinian", "AT": "Austrian",
            "AU": "Australian", "AZ": "Azerbaijani", "BA": "Citizen of Bosnia and Herzegovina",
            "BB": "Barbadian", "BD": "Bangladeshi", "BE": "Belgian", "BF": "Burkinan", "BG": "Bulgarian",
            "BH": "Bahraini", "BI": "Burundian", "BJ": "Beninese", "BN": "Bruneian", "BO": "Bolivian",
            "BR": "Brazilian", "BS": "Bahamian", "BT": "Bhutanese", "BW": "Botswanan", "BY": "Belarusian",
            "BZ": "Belizean", "CA": "Canadian", "CD": "Congolese (DRC)", "CF": "Central African",
            "CG": "Congolese (Republic of the Congo)", "CH": "Swiss", "CI": "Ivorian", "CL": "Chilean",
            "CM": "Cameroonian", "CN": "Chinese", "CO": "Colombian", "CR": "Costa Rican", "CU": "Cuban",
            "CV": "Cape Verdean", "CY": "Cypriot", "CZ": "Czech", "DE": "German", "DJ": "Djiboutian",
            "DK": "Danish", "DM": "Dominican", "DO": "Citizen of the Dominican Republic", "DZ": "Algerian",
            "EC": "Ecuadorean", "EE": "Estonian", "EG": "Egyptian", "ER": "Eritrean", "ES": "Spanish",
            "ET": "Ethiopian", "FI": "Finnish", "FJ": "Fijian", "FM": "Micronesian", "FR": "French",
            "GA": "Gabonese", "GB": "British", "GD": "Grenadian", "GE": "Georgian", "GH": "Ghanaian",
            "GM": "Gambian", "GN": "Guinean", "GQ": "Equatorial Guinean", "GR": "Greek", "GT": "Guatemalan",
            "GW": "Citizen of Guinea-Bissau", "GY": "Guyanese", "HN": "Honduran", "HR": "Croatian",
            "HT": "Haitian", "HU": "Hungarian", "ID": "Indonesian", "IE": "Irish", "IL": "Israeli",
            "IN": "Indian", "IQ": "Iraqi", "IR": "Iranian", "IS": "Icelandic", "IT": "Italian",
            "JM": "Jamaican", "JO": "Jordanian", "JP": "Japanese", "KE": "Kenyan", "KG": "Kyrgyz",
            "KH": "Cambodian", "KI": "Citizen of Kiribati", "KM": "Comoran",
            "KN": "Citizen of St Christopher (St Kitts) and Nevis", "KP": "North Korean",
            "KR": "South Korean", "KW": "Kuwaiti", "KZ": "Kazakh", "LA": "Lao", "LB": "Lebanese",
            "LC": "St Lucian", "LI": "Liechtenstein citizen", "LK": "Sri Lankan", "LR": "Liberian",
            "LS": "Citizen of Lesotho", "LT": "Lithuanian", "LU": "Luxembourger", "LV": "Latvian",
            "LY": "Libyan", "MA": "Moroccan", "MC": "Monegasque", "MD": "Moldovan", "ME": "Montenegrin",
            "MG": "Citizen of Madagascar", "MH": "Marshallese", "MK": "Macedonian", "ML": "Malian",
            "MM": "Burmese", "MN": "Mongolian", "MR": "Mauritanian", "MT": "Maltese", "MU": "Mauritian",
            "MV": "Maldivian", "MW": "Malawian", "MX": "Mexican", "MY": "Malaysian", "MZ": "Mozambican",
            "NA": "Namibian", "NE": "Nigerien", "NG": "Nigerian", "NI": "Nicaraguan", "NL": "Dutch",
            "NO": "Norwegian", "NP": "Nepalese", "NR": "Nauruan", "NZ": "New Zealander", "OM": "Omani",
            "PA": "Panamanian", "PE": "Peruvian", "PG": "Papua New Guinean", "PH": "Filipino",
            "PK": "Pakistani", "PL": "Polish", "PS": "Palestinian", "PT": "Portuguese", "PW": "Palauan",
            "PY": "Paraguayan", "QA": "Qatari", "RO": "Romanian", "RS": "Serbian", "RU": "Russian",
            "RW": "Rwandan", "SA": "Saudi Arabian", "SB": "Solomon Islander", "SC": "Citizen of Seychelles",
            "SD": "Sudanese", "SE": "Swedish", "SG": "Singaporean", "SI": "Slovenian", "SK": "Slovak",
            "SL": "Sierra Leonean", "SM": "San Marinese", "SN": "Senegalese", "SO": "Somali",
            "SR": "Surinamese", "SS": "South Sudanese", "ST": "Sao Tomean", "SV": "Salvadorean",
            "SY": "Syrian", "SZ": "Swazi", "TD": "Chadian", "TG": "Togolese", "TH": "Thai", "TJ": "Tajik",
            "TL": "Timorese", "TM": "Turkmen", "TN": "Tunisian", "TO": "Tongan", "TR": "Turkish",
            "TT": "Trinidad and Tobago citizen", "TV": "Tuvaluan", "TW": "Taiwanese", "TZ": "Tanzanian",
            "UA": "Ukrainian", "UG": "Ugandan", "US": "American", "UY": "Uruguayan", "UZ": "Uzbek",
            "VA": "Vatican citizen", "VC": "Vincentian", "VE": "Venezuelan", "VN": "Vietnamese",
            "VU": "Citizen of Vanuatu", "WS": "Samoan", "XK": "Kosovan", "YE": "Yemeni",
            "ZA": "South African", "ZM": "Zambian", "ZW": "Zimbabwean"
        ]
        let aliases = [
            "AE": "UAE United Arab Emirates", "CV": "Cabo Verde Cape Verde",
            "CI": "Ivory Coast Côte d’Ivoire", "CZ": "Czech Republic",
            "GB": "UK Britain Great Britain United Kingdom Briton",
            "MM": "Myanmar Burma", "NR": "Nauru Naoero", "SZ": "Swaziland",
            "TL": "East Timor Timor-Leste", "TR": "Turkey Türkiye", "US": "USA United States"
        ]
        let options = citizenNames.compactMap { code, label -> NP299Choice? in
            guard code != "SG" else { return nil }
            let country = english.localizedString(forRegionCode: code) ?? ""
            return NP299Choice(label: label, searchTerms: [country, aliases[code] ?? ""].joined(separator: " "))
        } + [
            NP299Choice(label: "British National (Overseas)", searchTerms: "BN(O) Hong Kong"),
            NP299Choice(label: "Stateless")
        ]
        return [NP299Choice(label: "Singaporean", searchTerms: "Singapore")] +
            options.sorted { $0.label.localizedStandardCompare($1.label) == .orderedAscending }
    }()

    static let occupations = [
        "Accountant", "Accounts Assistant", "Administrative Assistant", "Administrator", "Analyst",
        "Architect", "Assistant", "Auditor", "Bank Employee", "Bank Teller", "Barista",
        "Business Analyst", "Business Development Executive", "Business Owner", "Caregiver",
        "Cashier", "Chef", "Civil Engineer", "Civil Servant", "Cleaner", "Clerk",
        "Compliance Officer", "Construction Worker", "Consultant", "Customer Service Officer",
        "Data Analyst", "Data Engineer", "Data Scientist", "Delivery Driver", "Delivery Rider",
        "Dentist", "Designer", "Doctor", "Driver", "Early Childhood Educator", "Electrical Engineer",
        "Electrician", "Engineer", "Executive", "Factory Worker", "Financial Adviser",
        "Financial Analyst", "Firefighter", "Food and Beverage Worker", "Freelancer",
        "Graphic Designer", "Hairdresser", "Healthcare Assistant", "Healthcare Worker", "Homemaker",
        "Hotel Receptionist", "Human Resources Executive", "Human Resources Manager", "IT Professional",
        "IT Support Technician", "Insurance Agent", "Interior Designer", "Investment Analyst",
        "Lab Technician", "Lawyer", "Lecturer", "Logistics Coordinator", "Logistics Worker",
        "Machine Operator", "Manager", "Marketing Executive", "Mechanic", "Mechanical Engineer",
        "Medical Officer", "Military Personnel", "National Serviceman", "Network Engineer",
        "Nurse", "Occupational Therapist", "Officer", "Operations Analyst", "Operations Executive",
        "Operations Manager", "Operations Staff", "Paramedic", "Pharmacist", "Photographer",
        "Physiotherapist", "Plumber", "Police Officer", "Private Hire Driver", "Product Manager",
        "Professional Driver", "Project Coordinator", "Project Manager", "Real Estate Agent",
        "Receptionist", "Registered Nurse", "Research Analyst", "Research Assistant", "Researcher",
        "Retail Assistant", "Retail Worker", "Retired", "Sales Executive", "Salesperson",
        "Security Analyst", "Security Officer", "Self-employed", "Site Supervisor",
        "Social Worker", "Software Developer", "Software Engineer", "Student", "Systems Analyst",
        "Taxi Driver", "Teacher", "Technician", "Trainer", "Truck Driver", "Tutor",
        "UI/UX Designer", "Unemployed", "Vehicle Technician", "Waiter", "Warehouse Assistant",
        "Warehouse Worker", "Web Developer"
    ].sorted { $0.localizedStandardCompare($1) == .orderedAscending }
        .map { NP299Choice(label: $0) }

    static let languages: [NP299Choice] = {
        let preferred = [
            NP299Choice(label: "English"), NP299Choice(label: "Mandarin", searchTerms: "Chinese"),
            NP299Choice(label: "Malay", searchTerms: "Bahasa Melayu"), NP299Choice(label: "Tamil")
        ]
        let variants = ["Cantonese", "Hakka", "Hokkien", "Teochew", "Tagalog",
                        "Singapore Sign Language", "British Sign Language", "American Sign Language"]
        let names = Locale.LanguageCode.isoLanguageCodes.compactMap { english.localizedString(forLanguageCode: $0.identifier) }
        let first = Set(preferred.map(\.label) + ["Chinese"])
        let other = Set(variants + names).subtracting(first)
        return preferred + other.sorted { $0.localizedStandardCompare($1) == .orderedAscending }.map { NP299Choice(label: $0) }
    }()
}

struct NP299ChoiceField: View {
    let title: String
    let options: [NP299Choice]
    let selected: String
    var required = false
    var allowsOther = false
    let onSelect: (String) -> Void

    @State private var showingOptions = false

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HTXFieldLabel(text: title, required: required, color: HTXTheme.primaryPurple, font: .caption.weight(.semibold))
            Button {
                showingOptions = true
            } label: {
                HStack {
                    Text(selected.isEmpty ? "Select \(title.lowercased())" : selected)
                        .foregroundStyle(selected.isEmpty ? .secondary : .primary)
                    Spacer()
                    Image(systemName: "chevron.down")
                        .font(.footnote.weight(.semibold))
                        .foregroundStyle(HTXTheme.primaryPurple)
                }
                .frame(minHeight: 32)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel(title)
            .accessibilityValue(selected.isEmpty ? "Not selected" : selected)
            .accessibilityIdentifier("np299-choose-" + title.lowercased())
        }
        .sheet(isPresented: $showingOptions) {
            NP299ChoiceList(title: title, options: options, selected: selected, allowsOther: allowsOther) { value in
                showingOptions = false
                onSelect(value)
            }
            .presentationDetents([.large])
        }
    }
}

private struct NP299ChoiceList: View {
    let title: String
    let options: [NP299Choice]
    let selected: String
    let allowsOther: Bool
    let onSelect: (String) -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var search = ""

    var body: some View {
        let query = search.trimmingCharacters(in: .whitespacesAndNewlines)
        NavigationStack {
            List {
                ForEach(options.filter { $0.matches(query) }) { option in
                    row(option.label)
                }
                if allowsOther {
                    row("Others")
                    if !selected.isEmpty {
                        Button("Clear selection", role: .destructive) { onSelect("") }
                    }
                }
            }
            .searchable(text: $search, placement: .navigationBarDrawer(displayMode: .always), prompt: "Search \(title.lowercased())")
            .navigationTitle(title)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
            }
        }
        .tint(HTXTheme.primaryPurple)
    }

    private func row(_ value: String) -> some View {
        Button {
            onSelect(value)
        } label: {
            HStack {
                Text(value).foregroundStyle(.primary)
                Spacer()
                if selected == value {
                    Image(systemName: "checkmark").foregroundStyle(HTXTheme.primaryPurple)
                }
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}
