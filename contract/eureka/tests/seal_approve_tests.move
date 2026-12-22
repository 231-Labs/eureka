#[test_only]
module eureka::seal_approve_tests {

    use std::string::{ String };
    use sui::{ address, balance, hex, test_scenario as ts };
    use eureka::eureka::{ Self, Printer, PrinterCap, PrinterRegistry };
    use eureka::print_job;

    const DESIGNER: address = @0xA11CE;
    const PRINTER_OWNER: address = @0xB0B;

    /// Seal id used by the frontend: 32-byte minter address followed by a nonce.
    fun seal_id(owner: address, nonce: u8): vector<u8> {
        let mut id = address::to_bytes(owner);
        id.append(vector[0, 0, 0, 0, 0, 0, 0, nonce]);
        id
    }

    fun resource(id: vector<u8>): Option<String> {
        option::some(hex::encode(id).to_string())
    }

    /// Registers a printer holding a job for `customer`, then calls `seal_approve` with `id` as `caller`.
    fun approve(customer: address, job_resource: Option<String>, id: vector<u8>, caller: address) {
        let mut scenario = ts::begin(PRINTER_OWNER);
        eureka::test_init_for_testing(scenario.ctx());

        scenario.next_tx(PRINTER_OWNER);
        let mut registry = scenario.take_shared<PrinterRegistry>();
        let cap = eureka::register_printer(&mut registry, b"p".to_string(), scenario.ctx());
        ts::return_shared(registry);

        scenario.next_tx(caller);
        let mut printer = scenario.take_shared<Printer>();
        let job = print_job::create_print_job(
            customer,
            b"sculpt".to_string(),
            object::id_from_address(@0x5C),
            option::none(),
            job_resource,
            balance::zero(),
            object::id(&printer),
            scenario.ctx(),
        );
        eureka::add_print_job_field(&mut printer, b"print_job", job);
        eureka::seal_approve(id, &printer, &cap, scenario.ctx());

        ts::return_shared(printer);
        transfer::public_transfer<PrinterCap>(cap, PRINTER_OWNER);
        scenario.end();
    }

    #[test]
    fun approves_the_file_of_the_job() {
        let id = seal_id(DESIGNER, 1);
        approve(DESIGNER, resource(id), id, PRINTER_OWNER);
    }

    /// A printer owner with a job of their own must not open someone else's file.
    #[test, expected_failure(abort_code = eureka::ESealIdMismatch)]
    fun rejects_another_users_file() {
        approve(PRINTER_OWNER, resource(seal_id(PRINTER_OWNER, 1)), seal_id(DESIGNER, 1), PRINTER_OWNER);
    }

    /// A job for one file does not open another file of the same designer.
    #[test, expected_failure(abort_code = eureka::ESealIdMismatch)]
    fun rejects_another_file_of_the_same_designer() {
        approve(DESIGNER, resource(seal_id(DESIGNER, 1)), seal_id(DESIGNER, 2), PRINTER_OWNER);
    }

    /// `seal_resource_id` is free text at mint, so a sculpt can copy a victim's id.
    #[test, expected_failure(abort_code = eureka::ESealIdNotOwnedByCustomer)]
    fun rejects_a_sculpt_that_copies_a_victims_id() {
        let id = seal_id(DESIGNER, 1);
        approve(PRINTER_OWNER, resource(id), id, PRINTER_OWNER);
    }

    #[test, expected_failure(abort_code = eureka::ESealIdMismatch)]
    fun rejects_a_job_without_a_seal_id() {
        approve(DESIGNER, option::none(), seal_id(DESIGNER, 1), PRINTER_OWNER);
    }

    #[test, expected_failure(abort_code = eureka::ENotPrinterOwner)]
    fun rejects_a_caller_who_is_not_the_printer_owner() {
        let id = seal_id(DESIGNER, 1);
        approve(DESIGNER, resource(id), id, DESIGNER);
    }
}
