#![no_std]
use soroban_sdk::{contract, contractimpl, contracttype, token, Address, Env, Vec, Symbol, IntoVal};

#[contracttype]
pub enum DataKey {
    Admin,
    Vault,
    Router,
    XlmToken,
    UsdcToken,
    LpPair,
    TotalDeposited,
}

#[contract]
pub struct YieldStrategy;

#[contractimpl]
impl YieldStrategy {
    /// Initialize the yield strategy
    pub fn initialize(
        env: Env,
        admin: Address,
        vault: Address,
        router: Address,
        xlm_token: Address,
        usdc_token: Address,
        lp_pair: Address,
    ) {
        if env.storage().instance().has(&DataKey::Admin) {
            panic!("Already initialized");
        }

        env.storage().instance().set(&DataKey::Admin, &admin);
        env.storage().instance().set(&DataKey::Vault, &vault);
        env.storage().instance().set(&DataKey::Router, &router);
        env.storage().instance().set(&DataKey::XlmToken, &xlm_token);
        env.storage().instance().set(&DataKey::UsdcToken, &usdc_token);
        env.storage().instance().set(&DataKey::LpPair, &lp_pair);
        env.storage().instance().set(&DataKey::TotalDeposited, &0i128);

        env.storage().instance().extend_ttl(17280, 17280 * 30);
    }

    /// Deposit XLM and add to Soroswap LP
    pub fn deposit(env: Env, from: Address, amount: i128) -> i128 {
        from.require_auth();

        let vault: Address = env.storage().instance().get(&DataKey::Vault).unwrap();
        if from != vault {
            panic!("Only vault can deposit");
        }

        let xlm_token: Address = env.storage().instance().get(&DataKey::XlmToken).unwrap();
        let usdc_token: Address = env.storage().instance().get(&DataKey::UsdcToken).unwrap();
        let router: Address = env.storage().instance().get(&DataKey::Router).unwrap();

        // Transfer XLM from vault to this contract
        let xlm_client = token::Client::new(&env, &xlm_token);
        xlm_client.transfer(&from, &env.current_contract_address(), &amount);

        let half = amount / 2;
        let deadline = env.ledger().timestamp() + 3600;

        // Approve router to spend XLM for swap
        xlm_client.approve(&env.current_contract_address(), &router, &half, &(env.ledger().sequence() + 1000));

        // Swap half XLM to USDC
        let path: Vec<Address> = Vec::from_array(&env, [xlm_token.clone(), usdc_token.clone()]);
        let swap_amounts: Vec<i128> = env.invoke_contract(
            &router,
            &Symbol::new(&env, "swap_exact_tokens_for_tokens"),
            (half, 0i128, path, env.current_contract_address(), deadline).into_val(&env)
        );
        let usdc_out = swap_amounts.get(1).unwrap();

        // Approve for liquidity
        let xlm_for_lp = amount - half;
        xlm_client.approve(&env.current_contract_address(), &router, &xlm_for_lp, &(env.ledger().sequence() + 1000));

        let usdc_client = token::Client::new(&env, &usdc_token);
        usdc_client.approve(&env.current_contract_address(), &router, &usdc_out, &(env.ledger().sequence() + 1000));

        // Add liquidity
        let result: (i128, i128, i128) = env.invoke_contract(
            &router,
            &Symbol::new(&env, "add_liquidity"),
            (
                xlm_token,
                usdc_token,
                xlm_for_lp,
                usdc_out,
                0i128,
                0i128,
                env.current_contract_address(),
                deadline,
            ).into_val(&env)
        );

        let liquidity = result.2;

        // Update total deposited
        let total: i128 = env.storage().instance().get(&DataKey::TotalDeposited).unwrap_or(0);
        env.storage().instance().set(&DataKey::TotalDeposited, &(total + amount));

        env.storage().instance().extend_ttl(17280, 17280 * 30);

        liquidity
    }

    /// Withdraw all and return XLM to vault
    pub fn withdraw(env: Env, to: Address) -> i128 {
        let vault: Address = env.storage().instance().get(&DataKey::Vault).unwrap();
        if to != vault {
            panic!("Only vault can withdraw");
        }

        let xlm_token: Address = env.storage().instance().get(&DataKey::XlmToken).unwrap();
        let usdc_token: Address = env.storage().instance().get(&DataKey::UsdcToken).unwrap();
        let router: Address = env.storage().instance().get(&DataKey::Router).unwrap();
        let lp_pair: Address = env.storage().instance().get(&DataKey::LpPair).unwrap();

        let deadline = env.ledger().timestamp() + 3600;

        // Get LP balance
        let lp_client = token::Client::new(&env, &lp_pair);
        let lp_balance = lp_client.balance(&env.current_contract_address());

        if lp_balance == 0 {
            return 0;
        }

        // Approve router to spend LP
        lp_client.approve(&env.current_contract_address(), &router, &lp_balance, &(env.ledger().sequence() + 1000));

        // Remove liquidity
        let result: (i128, i128) = env.invoke_contract(
            &router,
            &Symbol::new(&env, "remove_liquidity"),
            (
                xlm_token.clone(),
                usdc_token.clone(),
                lp_balance,
                0i128,
                0i128,
                env.current_contract_address(),
                deadline,
            ).into_val(&env)
        );

        let xlm_received = result.0;
        let usdc_received = result.1;

        // Swap USDC back to XLM
        let usdc_client = token::Client::new(&env, &usdc_token);
        usdc_client.approve(&env.current_contract_address(), &router, &usdc_received, &(env.ledger().sequence() + 1000));

        let path: Vec<Address> = Vec::from_array(&env, [usdc_token, xlm_token.clone()]);
        let swap_amounts: Vec<i128> = env.invoke_contract(
            &router,
            &Symbol::new(&env, "swap_exact_tokens_for_tokens"),
            (usdc_received, 0i128, path, env.current_contract_address(), deadline).into_val(&env)
        );
        let xlm_from_swap = swap_amounts.get(1).unwrap();

        let total_xlm = xlm_received + xlm_from_swap;

        // Transfer all XLM to vault
        let xlm_client = token::Client::new(&env, &xlm_token);
        xlm_client.transfer(&env.current_contract_address(), &to, &total_xlm);

        // Reset total deposited
        env.storage().instance().set(&DataKey::TotalDeposited, &0i128);

        total_xlm
    }

    /// Harvest yield - calculate profit and send to vault
    pub fn harvest(env: Env) -> i128 {
        let admin: Address = env.storage().instance().get(&DataKey::Admin).unwrap();
        admin.require_auth();

        let vault: Address = env.storage().instance().get(&DataKey::Vault).unwrap();
        let xlm_token: Address = env.storage().instance().get(&DataKey::XlmToken).unwrap();
        let usdc_token: Address = env.storage().instance().get(&DataKey::UsdcToken).unwrap();
        let router: Address = env.storage().instance().get(&DataKey::Router).unwrap();
        let lp_pair: Address = env.storage().instance().get(&DataKey::LpPair).unwrap();

        let total_deposited: i128 = env.storage().instance().get(&DataKey::TotalDeposited).unwrap_or(0);

        if total_deposited == 0 {
            return 0;
        }

        let deadline = env.ledger().timestamp() + 3600;

        // Get LP balance
        let lp_client = token::Client::new(&env, &lp_pair);
        let lp_balance = lp_client.balance(&env.current_contract_address());

        if lp_balance == 0 {
            return 0;
        }

        // Approve and remove all liquidity
        lp_client.approve(&env.current_contract_address(), &router, &lp_balance, &(env.ledger().sequence() + 1000));

        let result: (i128, i128) = env.invoke_contract(
            &router,
            &Symbol::new(&env, "remove_liquidity"),
            (
                xlm_token.clone(),
                usdc_token.clone(),
                lp_balance,
                0i128,
                0i128,
                env.current_contract_address(),
                deadline,
            ).into_val(&env)
        );

        let xlm_received = result.0;
        let usdc_received = result.1;

        // Swap USDC to XLM
        let usdc_client = token::Client::new(&env, &usdc_token);
        usdc_client.approve(&env.current_contract_address(), &router, &usdc_received, &(env.ledger().sequence() + 1000));

        let path: Vec<Address> = Vec::from_array(&env, [usdc_token.clone(), xlm_token.clone()]);
        let swap_amounts: Vec<i128> = env.invoke_contract(
            &router,
            &Symbol::new(&env, "swap_exact_tokens_for_tokens"),
            (usdc_received, 0i128, path, env.current_contract_address(), deadline).into_val(&env)
        );
        let xlm_from_swap = swap_amounts.get(1).unwrap();

        let total_xlm = xlm_received + xlm_from_swap;

        // Calculate yield (profit above deposited)
        let yield_amount = if total_xlm > total_deposited {
            total_xlm - total_deposited
        } else {
            0
        };

        // Keep principal, send yield to vault
        let xlm_client = token::Client::new(&env, &xlm_token);

        if yield_amount > 0 {
            xlm_client.transfer(&env.current_contract_address(), &vault, &yield_amount);
        }

        // Re-add liquidity with remaining XLM
        let remaining = total_xlm - yield_amount;
        if remaining > 0 {
            let half = remaining / 2;

            xlm_client.approve(&env.current_contract_address(), &router, &half, &(env.ledger().sequence() + 1000));

            let path2: Vec<Address> = Vec::from_array(&env, [xlm_token.clone(), usdc_token.clone()]);
            let swap2: Vec<i128> = env.invoke_contract(
                &router,
                &Symbol::new(&env, "swap_exact_tokens_for_tokens"),
                (half, 0i128, path2, env.current_contract_address(), deadline).into_val(&env)
            );
            let new_usdc = swap2.get(1).unwrap();

            let xlm_for_lp = remaining - half;
            xlm_client.approve(&env.current_contract_address(), &router, &xlm_for_lp, &(env.ledger().sequence() + 1000));
            usdc_client.approve(&env.current_contract_address(), &router, &new_usdc, &(env.ledger().sequence() + 1000));

            let _: (i128, i128, i128) = env.invoke_contract(
                &router,
                &Symbol::new(&env, "add_liquidity"),
                (
                    xlm_token,
                    usdc_token,
                    xlm_for_lp,
                    new_usdc,
                    0i128,
                    0i128,
                    env.current_contract_address(),
                    deadline,
                ).into_val(&env)
            );
        }

        env.storage().instance().extend_ttl(17280, 17280 * 30);

        yield_amount
    }

    /// Get LP token balance
    pub fn get_lp_balance(env: Env) -> i128 {
        let lp_pair: Address = env.storage().instance().get(&DataKey::LpPair).unwrap();
        let lp_client = token::Client::new(&env, &lp_pair);
        lp_client.balance(&env.current_contract_address())
    }

    /// Get total deposited
    pub fn get_total_deposited(env: Env) -> i128 {
        env.storage().instance().get(&DataKey::TotalDeposited).unwrap_or(0)
    }
}
